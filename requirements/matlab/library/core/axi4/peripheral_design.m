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
        AXI_ADDR_WIDTH = 32;
        AXI_DATA_WIDTH = 32;
        AXI_STRB_WIDTH = 4;
        OKAY = 0;
        EXOKAY = 1;
        SLVERR = 2;
        DECERR = 3;
        FIXED = 0;
        INCR = 1;
        WRAP = 2;
    end

    properties (SetAccess = private)
        id_width
    end

    properties (Access = private)
        aw = [];
        ar = [];
        w = [];
        b = [];
        r = [];
    end

    methods
        % Initialize the debugger and the AXI4 interface state.
        function obj = peripheral_design(base_addr, id_width)
            if nargin < 1
                base_addr = 0;
            end
            if nargin < 2
                id_width = 4;
            end
            obj.set_base(base_addr);
            validateattributes(id_width, {'numeric'}, {'scalar', 'integer', '>=', 1, '<=', 16});
            obj.id_width = id_width;
        end

        % Buffer independent address and data handshakes and hold B and R responses under backpressure.
        function o = tick(obj, varargin)
            s = obj.inputs(struct('awvalid', false, 'awaddr', 0, 'awlen', 0, 'awsize', 2, ...
                'awburst', 1, 'awid', 0, 'awlock', 0, 'awcache', 0, 'awprot', 0, 'awqos', 0, 'awregion', 0, ...
                'wvalid', false, 'wdata', 0, 'wstrb', 15, 'wlast', true, 'bready', false, ...
                'arvalid', false, 'araddr', 0, 'arlen', 0, 'arsize', 2, 'arburst', 1, 'arid', 0, 'arlock', 0, ...
                'arcache', 0, 'arprot', 0, 'arqos', 0, 'arregion', 0, 'rready', false, 'aresetn', true, ...
                'core_halted', false, 'core_pc_valid', false, 'core_pc', 0, ...
                'dbg_req_ready', false, 'dbg_rsp_valid', false, 'dbg_rsp_rdata', 0, 'dbg_rsp_error', false), varargin{:});
            obj.core_halted = logical(s.core_halted);
            if ~s.aresetn
                obj.clear_channels();
                obj.reset_core();
            end
            o = struct('awready', s.aresetn && isempty(obj.aw) && isempty(obj.b), ...
                'wready', s.aresetn && isempty(obj.w) && isempty(obj.b), ...
                'arready', s.aresetn && isempty(obj.ar) && isempty(obj.r), ...
                'bvalid', ~isempty(obj.b), 'bid', 0, 'bresp', obj.OKAY, 'rvalid', ~isempty(obj.r), ...
                'rid', 0, 'rdata', uint32(0), 'rresp', obj.OKAY, 'rlast', false);
            o = obj.debug_outputs(o);
            if o.bvalid
                o.bid = obj.b.ident;
                o.bresp = obj.b.resp;
            end
            if o.rvalid
                o.rid = obj.r.ident;
                o.rdata = obj.r.data;
                o.rresp = obj.r.resp;
                o.rlast = obj.r.last;
            end
            if ~s.aresetn
                return;
            end
            if o.bvalid && s.bready
                obj.b = [];
            end
            if o.rvalid && s.rready
                if obj.r.last
                    obj.ar = [];
                end
                obj.r = [];
            end
            if s.awvalid && o.awready
                obj.aw = obj.burst(s.awaddr, s.awlen, s.awsize, s.awburst, s.awid, s.awlock);
            end
            if s.arvalid && o.arready
                obj.ar = obj.burst(s.araddr, s.arlen, s.arsize, s.arburst, s.arid, s.arlock);
            end
            if s.wvalid && o.wready
                obj.w = struct('data', s.wdata, 'strobe', s.wstrb, 'last', logical(s.wlast));
            end
            % Buffer W independently so write data may precede its address.
            if ~isempty(obj.aw) && ~isempty(obj.w)
                t = obj.aw;
                w = obj.w;
                expected = t.index == t.count;
                if w.last ~= expected
                    t.resp = max(t.resp, obj.SLVERR);
                elseif ~isempty(t.addresses)
                    a = t.addresses(t.index);
                    try
                        obj.byte_mask(w.strobe);
                        assert(bitand(uint32(w.strobe), bitcmp(obj.lanes(a, t.size))) == 0, ...
                            'DBG:Access', 'Strobe outside transfer lanes');
                        obj.write_word(a, w.data, w.strobe);
                    catch exc
                        if ~obj.is_bus_error(exc)
                            rethrow(exc);
                        end
                        t.resp = max(t.resp, obj.error_response(exc));
                    end
                end
                obj.w = [];
                t.index = t.index+1;
                obj.aw = t;
                if expected || w.last
                    obj.b = struct('ident', t.ident, 'resp', t.resp);
                    obj.aw = [];
                end
            elseif ~isempty(obj.ar) && isempty(obj.r)
                t = obj.ar;
                d = uint32(0);
                resp = t.resp;
                if ~isempty(t.addresses)
                    a = t.addresses(t.index);
                    try
                        d = obj.read_word(a, obj.lanes(a, t.size));
                    catch exc
                        if ~obj.is_bus_error(exc)
                            rethrow(exc);
                        end
                        resp = obj.error_response(exc);
                    end
                end
                obj.r = struct('ident', t.ident, 'data', d, 'resp', resp, 'last', t.index == t.count);
                t.index = t.index+1;
                obj.ar = t;
            end
            obj.advance(o, s);
        end
    end

    methods (Access = private)
        % Discard outstanding AXI4 channel state on reset.
        function clear_channels(obj)
            obj.aw = [];
            obj.ar = [];
            obj.w = [];
            obj.b = [];
            obj.r = [];
        end

        % Validate the burst and compute beat addresses without crossing a 4 KiB boundary.
        function t = burst(obj, address, len, size_code, kind, ident, lock)
            a = double(address);
            n = double(len)+1;
            z = double(size_code);
            count_valid = isscalar(n) && isfinite(n) && n == floor(n) && n >= 1 && n <= 256;
            valid = count_valid && any(z == [0 1 2]) && a >= 0 && a <= 4294967295 && a == floor(a) && ...
                mod(a, 2^z) == 0 && any(kind == [obj.FIXED obj.INCR obj.WRAP]) && ~lock && ...
                (kind ~= obj.FIXED || n <= 16) && (kind ~= obj.WRAP || any(n == [2 4 8 16])) && ...
                ident >= 0 && ident<2^obj.id_width && ident == floor(ident);
            addresses = [];
            if valid
                step = 2^z;
                boundary = floor(a/(n*step))*(n*step);
                if kind == obj.FIXED
                    addresses = repmat(a, 1, n);
                else
                    addresses = a+(0:n-1)*step;
                end
                if kind == obj.WRAP
                    addresses = boundary+mod(addresses-boundary, n*step);
                end
                valid = all(floor(addresses/4096) == floor(a/4096)) && ...
                    all(floor((addresses+step-1)/4096) == floor(a/4096)) && all(addresses+step-1 <= 4294967295);
            end
            resp = obj.OKAY;
            if ~valid
                addresses = [];
                resp = obj.SLVERR;
            end
            t = struct('addresses', addresses, 'count', max(1, min(n, 256)), 'index', 1, 'size', z, 'ident', ident, 'resp', resp);
        end

        % Translate an address decode or register access failure to an AXI4 response.
        function r = error_response(obj, exc)
            r = obj.SLVERR;
            if strcmp(exc.identifier, 'DBG:Decode')
                r = obj.DECERR;
            end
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
