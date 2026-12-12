// Copyright (c) 2020-2024 by the author(s)
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
// Author(s):
// Paco Reina Campo <pacoreinacampo@queenfield.tech>

package tl;

/** DBG functional model for the TL certification. */
public final class peripheral_design extends RegisterWindow {
  public peripheral_design() {
    this(0);
  }

  private enum Phase { IDLE, REQUEST, RESPONSE }
  private Phase phase = Phase.IDLE;
  private int opcode, interruptEnable;
  private long address, writeData, readData, requestAddress, requestData, lastPc, breakAddress;
  private boolean done, failed, breakEnabled, breakHit, breakSeen, breakPending;
  private boolean halted, pcValid, requestReady, responseValid, responseError;
  private long pc, responseData;

  public peripheral_design(long baseAddress) {
    super(baseAddress, 36);
  }

  /** Set target inputs before advancing the debug clock. */
  public void target(boolean halted, boolean pcValid, long pc, boolean requestReady,
      boolean responseValid, long responseData, boolean responseError) {
    this.halted = halted;
    this.pcValid = pcValid;
    this.pc = pc & WORD;
    this.requestReady = requestReady;
    this.responseValid = responseValid;
    this.responseData = responseData & WORD;
    this.responseError = responseError;
  }

  public boolean requestValid() { return phase == Phase.REQUEST; }
  public boolean responseReady() { return phase == Phase.RESPONSE; }
  public int requestOpcode() { return requestValid() ? opcode : 0; }
  public long requestAddress() { return requestValid() ? requestAddress : 0; }
  public long requestData() { return requestValid() ? requestData : 0; }

  public boolean irq() {
    return (interruptEnable & ((done ? 1 : 0) | (failed ? 2 : 0) | (breakHit ? 4 : 0))) != 0;
  }

  private void start(int command) {
    opcode = command;
    requestAddress = command >= 4 ? address : 0;
    requestData = command == 5 ? writeData : 0;
    phase = Phase.REQUEST;
    done = failed = false;
  }

  @Override
  public void reset() {
    phase = Phase.IDLE;
    opcode = interruptEnable = 0;
    address = writeData = readData = requestAddress = requestData = lastPc = breakAddress = 0;
    done = failed = breakEnabled = breakHit = breakSeen = breakPending = false;
  }

  @Override
  public void advance() {
    Phase before = phase;
    if (pcValid) {
      lastPc = pc;
    }
    if (before == Phase.REQUEST && requestReady) {
      phase = Phase.RESPONSE;
    } else if (before == Phase.RESPONSE && responseValid) {
      phase = Phase.IDLE;
      failed = responseError;
      done = !failed;
      if (done && opcode == 4) {
        readData = responseData;
      }
    }
    boolean match = breakEnabled && pcValid && pc == breakAddress;
    if (!halted && match && !breakSeen) {
      breakHit = breakPending = true;
    }
    breakSeen = match;
    if (halted || !breakEnabled) {
      breakPending = false;
    } else if (before == Phase.IDLE && breakPending) {
      breakPending = false;
      start(1);
    }
  }

  @Override
  protected long readRegister(long offset, boolean consume) {
    switch ((int) offset) {
      case 0: return 0;
      case 4: return (phase != Phase.IDLE ? 1 : 0) | (halted ? 2 : 0) | (done ? 4 : 0) |
          (failed ? 8 : 0) | (breakHit ? 16 : 0);
      case 8: return address;
      case 12: return writeData;
      case 16: return readData;
      case 20: return interruptEnable;
      case 24: return breakAddress;
      case 28: return breakEnabled ? 1 : 0;
      case 32: return lastPc;
      default: throw new AssertionError(offset);
    }
  }

  @Override
  protected boolean writeRegister(long offset, long data, long mask, boolean commit) {
    long value = merge(readRegister(offset, false), data, mask);
    int command = (int) value & 255;
    if (offset == 16 || offset == 32 || offset == 0 && command != 0 &&
        (command > 5 || phase != Phase.IDLE || halted == (command == 1))) {
      return false;
    }
    if (commit) {
      switch ((int) offset) {
        case 0: if (command != 0) { start(command); } break;
        case 4:
          long clear = data & mask;
          done &= (clear & 4) == 0;
          failed &= (clear & 8) == 0;
          breakHit &= (clear & 16) == 0;
          break;
        case 8: address = value; break;
        case 12: writeData = value; break;
        case 20: interruptEnable = (int) value & 7; break;
        case 24:
          if (value != breakAddress) {
            breakPending = breakSeen = false;
          }
          breakAddress = value;
          break;
        case 28: breakEnabled = (value & 1) != 0; break;
        default: throw new AssertionError(offset);
      }
    }
    return true;
  }
}

abstract class RegisterWindow {
  public static final int OKAY = 0;
  public static final int SLVERR = 2;
  public static final int DECERR = 3;
  protected static final long WORD = 0xffff_ffffL;
  protected final long baseAddress;
  private final long windowBytes;

  protected RegisterWindow(long baseAddress, long windowBytes) {
    if (baseAddress < 0 || (baseAddress & 3) != 0 ||
        windowBytes < 4 || windowBytes > 0x1_0000_0000L - baseAddress) {
      throw new IllegalArgumentException("Invalid register window");
    }
    this.baseAddress = baseAddress;
    this.windowBytes = windowBytes;
  }

  public static final class Response {
    public final long data;
    public final int code;

    Response(long data, int code) {
      this.data = data & WORD;
      this.code = code;
    }
  }

  /** Expand the four byte enables in little-endian order. */
  protected static long byteMask(int lanes) {
    long mask = 0;
    for (int lane = 0; lane < 4; lane++) {
      if ((lanes & (1 << lane)) != 0) {
        mask |= 0xffL << (8 * lane);
      }
    }
    return mask;
  }

  protected static long merge(long oldValue, long data, long mask) {
    return (oldValue & ~mask) | (data & mask);
  }

  protected static int lanes(long address, int size) {
    if (address < 0 || address > WORD || size < 0 || size > 2 ||
        (address & ((1 << size) - 1)) != 0) {
      return 0;
    }
    return ((1 << (1 << size)) - 1) << (address & 3);
  }

  protected boolean mapped(long offset) {
    return true;
  }

  protected boolean validRead(long offset, int lanes) {
    return true;
  }

  protected abstract long readRegister(long offset, boolean consume);
  protected abstract boolean writeRegister(long offset, long data, long mask, boolean commit);
  public abstract void reset();
  public void advance() {}

  /** Inspect or commit an access. Preview can never consume or update peripheral state. */
  public final Response access(long address, boolean write, long data, int strobe, boolean commit) {
    long offset = (address - baseAddress) & ~3L;
    if (address < baseAddress || address >= baseAddress + windowBytes || !mapped(offset)) {
      return new Response(0, DECERR);
    }
    if (strobe < 0 || strobe > 15 || write && (data & ~WORD) != 0) {
      return new Response(0, SLVERR);
    }
    long mask = byteMask(strobe);
    if (!write) {
      if (!validRead(offset, strobe)) {
        return new Response(0, SLVERR);
      }
      return new Response(mask == 0 ? 0 : readRegister(offset, commit) & mask, OKAY);
    }
    return new Response(0, mask == 0 || writeRegister(offset, data, mask, commit) ? OKAY : SLVERR);
  }

  public final long inspect(long offset) {
    Response response = access(baseAddress + offset, false, 0, 15, false);
    if (response.code != OKAY) {
      throw new IllegalArgumentException("Unmapped register");
    }
    return response.data;
  }


  /** TileLink UL accepts a single A request and holds D until the initiator is ready. */
  public static final class Bus {
    private final RegisterWindow core;
    private final int sourceLimit;
    private Output response;

    public static final class Request {
      public boolean valid, corrupt, responseReady;
      public int opcode = 4, size = 2, param, source, mask = 15;
      public long address, data;
    }

    public static final class Output {
      public boolean ready, valid, denied, corrupt;
      public int opcode, size, source;
      public long data;
    }

    public Bus(RegisterWindow core, int sourceWidth) {
      if (sourceWidth < 1 || sourceWidth > 16) {
        throw new IllegalArgumentException("Invalid source width");
      }
      this.core = core;
      sourceLimit = 1 << sourceWidth;
    }

    public Output tick(Request request, boolean reset) {
      Output out = new Output();
      if (reset) {
        response = null;
        core.reset();
        return new Output();
      }
      core.advance();
      out.ready = response == null;
      if (response != null) {
        out.valid = true;
        out.denied = response.denied;
        out.corrupt = response.corrupt;
        out.opcode = response.opcode;
        out.size = response.size;
        out.source = response.source;
        out.data = response.data;
        if (request.responseReady) {
          response = null;
        }
      }
      if (out.ready && request.valid) {
        int selected = lanes(request.address, request.size);
        boolean read = request.opcode == 4;
        boolean full = request.opcode == 0;
        boolean partial = request.opcode == 1;
        boolean valid = selected != 0 && request.param == 0 && !request.corrupt &&
            request.source >= 0 && request.source < sourceLimit &&
            ((read || full) && request.mask == selected || partial && (request.mask & ~selected) == 0);
        Response result = valid ? core.access(request.address, !read, request.data, request.mask, true)
            : new Response(0, SLVERR);
        response = new Output();
        response.valid = true;
        response.denied = result.code != OKAY;
        response.corrupt = response.denied && read;
        response.opcode = read ? 1 : 0;
        response.size = request.size;
        response.source = request.source;
        response.data = result.data;
      }
      return out;
    }
  }
}
