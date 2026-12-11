%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Copyright (c) 2020-2024 by the author(s)                                      ##
%%                                                                               ##
%% Permission is hereby granted, free of charge, to any person obtaining a copy  ##
%% of this software and associated documentation files (the "Software"), to deal ##
%% in the Software without restriction, including without limitation the rights  ##
%% to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     ##
%% copies of the Software, and to permit persons to whom the Software is         ##
%% furnished to do so, subject to the following conditions:                      ##
%%                                                                               ##
%% The above copyright notice and this permission notice shall be included in    ##
%% all copies or substantial portions of the Software.                           ##
%%                                                                               ##
%% THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    ##
%% IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      ##
%% FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   ##
%% AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        ##
%% LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, ##
%% OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     ##
%% THE SOFTWARE.                                                                 ##
%%                                                                               ##
%% ============================================================================= ##
%% Author(s):                                                                    ##
%%   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           ##
%%                                                                               ##
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

classdef peripheral_design < handle
    % Cycle-based on-chip debugger with the HDL register map.
    % Drive the processor state and request/response handshake on every bus tick.
    % Outputs reflect state before the simulated clock edge.
    % Reset the debug peer together with this model to discard outstanding commands.

    properties (Constant)
        % Byte offsets from the bus base address.
        COMMAND = 0;
        STATUS = 4;
        ADDR = 8;
        WDATA = 12;
        RDATA = 16;
        IRQ_ENABLE = 20;
        BREAK_ADDR = 24;
        BREAK_CTRL = 28;
        PC = 32;
    end

    properties (Constant, Access = private)
        DBG_IDLE = 0;
        DBG_REQUEST = 1;
        DBG_RESPONSE = 2;
        OP_HALT = 1;
        OP_READ = 4;
        OP_WRITE = 5;
    end

    properties (SetAccess = private)
        base_addr
    end

    properties (Access = private)
        core_halted = false
        address_stage = uint32(0)
        data_stage = uint32(0)
        read_data = uint32(0)
        break_addr = uint32(0)
        last_pc = uint32(0)
        irq_enable = uint32(0)
        break_enabled = false
        break_seen = false
        break_pending = false
        break_hit = false
        done = false
        failed = false
        phase = 0
        opcode = 0
        request_addr = uint32(0)
        request_data = uint32(0)
    end

    methods (Access = private)
        function set_base(obj, base_addr)
            validateattributes(base_addr, {'numeric'}, ...
                {'scalar', 'real', 'finite', 'integer', '>=', 0, '<=', 4294967260});
            assert(mod(double(base_addr), 4) == 0, 'DBG:Config', 'Base address must be word aligned');
            obj.base_addr = double(base_addr);
        end

        function reset_core(obj)
            % Clear debug state without changing the processor status input.
            obj.address_stage = uint32(0);
            obj.data_stage = uint32(0);
            obj.read_data = uint32(0);
            obj.break_addr = uint32(0);
            obj.last_pc = uint32(0);
            obj.irq_enable = uint32(0);
            obj.break_enabled = false;
            obj.break_seen = false;
            obj.break_pending = false;
            obj.break_hit = false;
            obj.done = false;
            obj.failed = false;
            obj.phase = obj.DBG_IDLE;
            obj.opcode = 0;
            obj.request_addr = uint32(0);
            obj.request_data = uint32(0);
        end

        function reg = decode(obj, address)
            address = double(address);
            assert(isscalar(address) && isfinite(address) && address == floor(address) && ...
                address >= obj.base_addr && address < obj.base_addr + 36, ...
                'DBG:Decode', 'Unmapped debug register address');
            reg = 4 * floor((address - obj.base_addr) / 4);
        end

        function value = read_word(obj, address, lanes)
            if nargin < 3
                lanes = 15;
            end
            value = bitand(obj.read_reg(obj.decode(address)), obj.byte_mask(lanes));
        end

        function write_word(obj, address, data, strobe)
            if nargin < 4
                strobe = 15;
            end
            reg = obj.decode(address);
            mask = obj.byte_mask(strobe);
            validateattributes(data, {'numeric'}, {'scalar', 'real', 'finite', 'integer', '>=', 0, '<=', 4294967295});
            if mask ~= 0
                obj.write_reg(reg, uint32(data), mask);
            end
        end

        function value = read_reg(obj, reg)
            % STATUS bits 0 through 4 are busy, halted, done, error, and breakpoint hit.
            switch reg
                case obj.COMMAND
                    value = uint32(0);
                case obj.STATUS
                    value = uint32((obj.phase ~= obj.DBG_IDLE) + 2 * obj.core_halted + ...
                        4 * obj.done + 8 * obj.failed + 16 * obj.break_hit);
                case obj.ADDR
                    value = obj.address_stage;
                case obj.WDATA
                    value = obj.data_stage;
                case obj.RDATA
                    value = obj.read_data;
                case obj.IRQ_ENABLE
                    value = obj.irq_enable;
                case obj.BREAK_ADDR
                    value = obj.break_addr;
                case obj.BREAK_CTRL
                    value = uint32(obj.break_enabled);
                otherwise
                    value = obj.last_pc;
            end
        end

        function write_reg(obj, reg, data, mask)
            % Merge enabled lanes. STATUS uses write-one-to-clear for its sticky bits.
            value = bitor(bitand(obj.read_reg(reg), bitcmp(mask)), bitand(data, mask));
            switch reg
                case obj.COMMAND
                    command = double(bitand(value, uint32(255)));
                    if command ~= 0
                        % HALT requires a running core. All other commands require a halted core.
                        assert(obj.phase == obj.DBG_IDLE && command <= obj.OP_WRITE && ...
                            obj.core_halted ~= (command == obj.OP_HALT), ...
                            'DBG:Access', 'Command is unsupported, busy, or invalid for the target state');
                        obj.start(command);
                    end
                case obj.STATUS
                    clear_bits = bitand(data, mask);
                    obj.done = obj.done && ~bitget(clear_bits, 3);
                    obj.failed = obj.failed && ~bitget(clear_bits, 4);
                    obj.break_hit = obj.break_hit && ~bitget(clear_bits, 5);
                case obj.ADDR
                    obj.address_stage = value;
                case obj.WDATA
                    obj.data_stage = value;
                case obj.IRQ_ENABLE
                    obj.irq_enable = bitand(value, uint32(7));
                case obj.BREAK_ADDR
                    if value ~= obj.break_addr
                        obj.break_seen = false;
                        obj.break_pending = false;
                    end
                    obj.break_addr = value;
                case obj.BREAK_CTRL
                    obj.break_enabled = logical(bitget(value, 1));
                otherwise
                    error('DBG:Access', 'Read-only debug register');
            end
        end

        function start(obj, command)
            % Capture the complete payload before the request can be stalled by the target.
            obj.phase = obj.DBG_REQUEST;
            obj.opcode = command;
            obj.done = false;
            obj.failed = false;
            obj.request_addr = uint32(0);
            obj.request_data = uint32(0);
            if command == obj.OP_READ || command == obj.OP_WRITE
                obj.request_addr = obj.address_stage;
            end
            if command == obj.OP_WRITE
                obj.request_data = obj.data_stage;
            end
        end

        function out = debug_outputs(obj, out)
            flags = uint32(obj.done + 2 * obj.failed + 4 * obj.break_hit);
            out.irq = bitand(obj.irq_enable, flags) ~= 0;
            out.dbg_req_valid = obj.phase == obj.DBG_REQUEST;
            out.dbg_req_op = 0;
            out.dbg_req_addr = uint32(0);
            out.dbg_req_wdata = uint32(0);
            out.dbg_rsp_ready = obj.phase == obj.DBG_RESPONSE;
            if out.dbg_req_valid
                out.dbg_req_op = obj.opcode;
                out.dbg_req_addr = obj.request_addr;
                out.dbg_req_wdata = obj.request_data;
            end
        end

        function advance(obj, out, signals)
            % Advance from pre-edge handshakes, so a new command cannot be accepted early.
            if signals.core_pc_valid
                obj.last_pc = uint32(signals.core_pc);
            end
            if out.dbg_req_valid && signals.dbg_req_ready
                obj.phase = obj.DBG_RESPONSE;
            elseif out.dbg_rsp_ready && signals.dbg_rsp_valid
                obj.phase = obj.DBG_IDLE;
                obj.failed = logical(signals.dbg_rsp_error);
                obj.done = ~obj.failed;
                if obj.done && obj.opcode == obj.OP_READ
                    obj.read_data = uint32(signals.dbg_rsp_rdata);
                end
            end

            % Queue a halt for a new match while running and clear it if already halted.
            % A held match does not retrigger, and a host command has priority.
            match = obj.break_enabled && signals.core_pc_valid && signals.core_pc == obj.break_addr;
            if ~obj.core_halted && match && ~obj.break_seen
                obj.break_hit = true;
                obj.break_pending = true;
            end
            obj.break_seen = match;
            if obj.core_halted || ~obj.break_enabled
                obj.break_pending = false;
            elseif ~out.dbg_req_valid && ~out.dbg_rsp_ready && obj.phase == obj.DBG_IDLE && obj.break_pending
                obj.break_pending = false;
                obj.start(obj.OP_HALT);
            end
        end
    end

    properties (Constant)
        PER_ADDR_WIDTH = 14;
        PER_DATA_WIDTH = 16;
        PER_WE_WIDTH = 2;
    end

    properties (SetAccess = private)
        read_snapshot = []
        last_error = ''
    end

    methods
        % Initialize the debugger and the BackBone interface state.
        function obj = peripheral_design(base_addr)
            if nargin < 1
                base_addr = hex2dec('180');
            end
            obj.set_base(base_addr);
            assert(obj.base_addr + 35 < 32768, 'DBG:Config', 'BackBone register window exceeds address space');
        end

        % Preview the selected read halfword without changing model state.
        function d = evaluate(obj, varargin)
            s = obj.inputs(struct('per_en', false, 'per_addr', 0, 'per_we', 0, 'puc_rst', false), varargin{:});
            d = uint32(0);
            if s.puc_rst || ~s.per_en || s.per_we ~= 0
                return;
            end
            try
                [~, r, high] = obj.address(s.per_addr);
                if high && ~isempty(obj.read_snapshot) && obj.read_snapshot.reg == r
                    d = obj.read_snapshot.high;
                else
                    d = bitand(bitshift(obj.read_reg(r), -8*high), uint32(65535));
                end
            catch exc
                if ~strcmp(exc.identifier, 'DBG:Decode')
                    rethrow(exc);
                end
            end
        end

        % Service the selected halfword and snapshot the high half on a low-half read.
        function o = tick(obj, varargin)
            s = obj.inputs(struct('per_en', false, 'per_addr', 0, 'per_din', 0, 'per_we', 0, ...
                'puc_rst', false, ...
                'core_halted', false, 'core_pc_valid', false, 'core_pc', 0, ...
                'dbg_req_ready', false, 'dbg_rsp_valid', false, 'dbg_rsp_rdata', 0, 'dbg_rsp_error', false), varargin{:});
            obj.core_halted = logical(s.core_halted);
            if s.puc_rst
                obj.reset_core();
                obj.read_snapshot = [];
                obj.last_error = '';
            end
            o = struct('per_dout', obj.evaluate('per_en', s.per_en, 'per_addr', s.per_addr, ...
                'per_we', s.per_we, 'puc_rst', s.puc_rst));
            o = obj.debug_outputs(o);
            if s.puc_rst
                return;
            end
            obj.last_error = '';
            if s.per_en
                try
                    [a, r, high] = obj.address(s.per_addr);
                    validateattributes(s.per_we, {'numeric', 'logical'}, {'scalar', 'integer', '>=', 0, '<=', 3});
                    validateattributes(s.per_din, {'numeric'}, {'scalar', 'integer', '>=', 0, '<=', 65535});
                    if s.per_we ~= 0
                        obj.read_snapshot = [];
                        obj.write_word(a, bitshift(uint32(s.per_din), 8*high), bitshift(uint32(s.per_we), high));
                    elseif ~high
                        obj.read_snapshot = struct('reg', r, 'high', bitshift(obj.read_reg(r), -16));
                    else
                        obj.read_snapshot = [];
                    end
                catch exc
                    if ~obj.is_bus_error(exc)
                        rethrow(exc);
                    end
                    if ~strcmp(exc.identifier, 'DBG:Decode')
                        obj.last_error = exc.message;
                    end
                end
            end
            obj.advance(o, s);
        end
    end

    methods (Access = private)
        % Decode the word address to a register and select its low or high half.
        function [a, r, h] = address(obj, word_addr)
            a = double(word_addr);
            assert(isscalar(a) && isfinite(a) && a == floor(a) && a >= 0 && a < 16384, 'DBG:Decode', 'Invalid word address');
            a = 2*a;
            r = obj.decode(a);
            h = mod(a-obj.base_addr, 4);
        end
    end

    methods (Static, Access = private)
        function s = inputs(s, varargin)
            if numel(varargin) == 1 && isstruct(varargin{1})
                t = varargin{1};
                assert(isscalar(t), 'DBG:Input', 'Expected scalar structure');
                names = fieldnames(t);
                for k = 1:numel(names)
                    n = names{k};
                    assert(isfield(s, n), 'DBG:Input', 'Unknown field: %s', n);
                    s.(n) = t.(n);
                end
            else
                assert(mod(numel(varargin), 2) == 0, 'DBG:Input', 'Expected name/value pairs');
                for k = 1:2:numel(varargin)
                    n = char(varargin{k});
                    assert(isfield(s, n), 'DBG:Input', 'Unknown field: %s', n);
                    s.(n) = varargin{k+1};
                end
            end
        end

        function s = lanes(address, size_code)
            a = double(address);
            n = double(size_code);
            assert(isscalar(a) && isfinite(a) && a >= 0 && a <= 4294967295 && a == floor(a) && ...
                isscalar(n) && any(n == [0 1 2]) && mod(a, 2^n) == 0, 'DBG:Access', 'Unsupported size or alignment');
            s = uint32((2^(2^n)-1)*2^mod(a, 4));
        end

        function mask = byte_mask(strobe)
            validateattributes(strobe, {'numeric', 'logical'}, {'scalar', 'real', 'finite', 'integer', 'nonnegative', '<=', 15});
            mask = uint32(0);
            for k = 0:3
                if bitget(uint32(strobe), k+1)
                    mask = bitor(mask, bitshift(uint32(255), 8*k));
                end
            end
        end

        function yes = is_bus_error(exc)
            yes = strncmp(exc.identifier, 'DBG:', 4) || strncmp(exc.identifier, 'MATLAB:expected', 15) || ...
                strncmp(exc.identifier, 'MATLAB:validators:', 18) || strncmp(exc.identifier, 'Octave:invalid-input-arg', 24);
        end

        function n = wait_count(n)
            validateattributes(n, {'numeric'}, {'scalar', 'real', 'finite', 'integer', 'nonnegative'});
            n = double(n);
        end
    end
end
