// Copyright (c) 2022-2023 by the author(s)
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
// Author(s):
// Paco Reina Campo <pacoreinacampo@queenfield.tech>

package lifecycle.dbg.ahb4

import chisel3._
import chisel3.util._

// Normalize each bus beat into a byte-masked access to the peripheral.
class RegisterAccess extends Bundle {
  val active = Output(Bool())
  val commit = Output(Bool())
  val write = Output(Bool())
  val address = Output(UInt(32.W))
  val data = Output(UInt(32.W))
  val lanes = Output(UInt(4.W))
  val readData = Input(UInt(32.W))
  val response = Input(UInt(2.W))
}

object ByteLanes {
  def mask(lanes: UInt): UInt = Cat((3 to 0 by -1).map(lane => Fill(8, lanes(lane))))

  def aligned(address: UInt, size: UInt): Bool =
    size === 0.U || (size === 1.U && !address(0)) ||
      (size === 2.U && address(1, 0) === 0.U)

  def select(address: UInt, size: UInt): UInt = {
    val lanes = MuxLookup(size, 0.U(4.W))(Seq(0.U -> 1.U, 1.U -> 3.U, 2.U -> 15.U))
    (lanes << address(1, 0))(3, 0)
  }
}

class BusPort() extends Bundle {
  val hsel = Input(Bool())
  val haddr = Input(UInt(32.W))
  val htrans = Input(UInt(2.W))
  val hwrite = Input(Bool())
  val hsize = Input(UInt(3.W))
  val hburst = Input(UInt(3.W))
  val hprot = Input(UInt(4.W))
  val hmastlock = Input(Bool())
  val hwdata = Input(UInt(32.W))
  val hready = Input(Bool())
  val hreadyout = Output(Bool())
  val hresp = Output(Bool())
  val hrdata = Output(UInt(32.W))
}

// A single protocol endpoint. Chisel reset clears pending bus transactions.
class BusAdapter(waitStates: Int = 0) extends Module {
  require(waitStates >= 0)
  val io = IO(new Bundle {
    val bus = new BusPort()
    val register = new RegisterAccess
  })
  // Save address-phase signals and sample write data in the subsequent data phase.
  val pending = RegInit(false.B)
  val address = Reg(UInt(32.W))
  val size = Reg(UInt(3.W))
  val write = Reg(Bool())
  val waitCount = RegInit(0.U(math.max(1, log2Ceil(waitStates + 1)).W))
  val errorSecond = RegInit(false.B)
  val active = !reset.asBool
  val dataPhase = active && pending && waitCount === 0.U && !errorSecond
  val aligned = ByteLanes.aligned(address, size)
  val failing = dataPhase && (!aligned || io.register.response =/= 0.U)

  io.register.active := dataPhase && aligned
  io.register.commit := io.register.active && io.bus.hready && !failing
  io.register.address := address
  io.register.write := write
  io.register.data := io.bus.hwdata
  io.register.lanes := ByteLanes.select(address, size)
  io.bus.hreadyout := active && (!pending || (waitCount === 0.U && !failing))
  io.bus.hresp := active && (failing || errorSecond)
  io.bus.hrdata := Mux(dataPhase && !write && !failing, io.register.readData, 0.U)

  when(active && pending && waitCount =/= 0.U) {
    waitCount := waitCount - 1.U
  }
  when(failing) { errorSecond := true.B }
  when(io.bus.hreadyout && io.bus.hready) {
    pending := io.bus.hsel && io.bus.htrans(1)
    errorSecond := false.B
    when(io.bus.hsel && io.bus.htrans(1)) {
      address := io.bus.haddr
      size := io.bus.hsize
      write := io.bus.hwrite
      waitCount := waitStates.U
    }
  }
}

// Bus reset clears protocol and peripheral state. RAM contents survive bus reset.
class PeripheralDesign(baseAddress: BigInt = 0, waitStates: Int = 0) extends Module {
  require(baseAddress >= 0 && baseAddress % 4 == 0 && baseAddress < BigInt("4294967296"))
  val io = IO(new Bundle {
    val busReset = Input(Bool())
    val bus = Vec(1, new BusPort())
    val halted = Input(Bool())
    val pcValid = Input(Bool())
    val pc = Input(UInt(32.W))
    val request = Decoupled(new Bundle {
      val opcode = UInt(3.W)
      val address = UInt(32.W)
      val data = UInt(32.W)
    })
    val response = Flipped(Decoupled(new Bundle {
      val data = UInt(32.W)
      val error = Bool()
    }))
    val irq = Output(Bool())
  })

  val activeReset = reset.asBool || io.busReset
  val adapters = Seq.fill(1)(withReset(activeReset) { Module(new BusAdapter(waitStates)) })
  for (port <- 0 until 1) {
    adapters(port).io.bus <> io.bus(port)
  }

  withReset(activeReset) {
    val idle :: requesting :: responding :: Nil = Enum(3)
    val phase = RegInit(idle)
    val opcode = RegInit(0.U(3.W))
    val stagedAddress = RegInit(0.U(32.W))
    val stagedData = RegInit(0.U(32.W))
    val requestAddress = RegInit(0.U(32.W))
    val requestData = RegInit(0.U(32.W))
    val readData = RegInit(0.U(32.W))
    val irqEnable = RegInit(0.U(3.W))
    val breakAddress = RegInit(0.U(32.W))
    val lastPc = RegInit(0.U(32.W))
    val breakEnabled = RegInit(false.B)
    val breakSeen = RegInit(false.B)
    val breakPending = RegInit(false.B)
    val breakHit = RegInit(false.B)
    val done = RegInit(false.B)
    val failed = RegInit(false.B)

    def start(command: UInt): Unit = {
      phase := requesting
      opcode := command
      done := false.B
      failed := false.B
      requestAddress := Mux(command === 4.U || command === 5.U, stagedAddress, 0.U)
      requestData := Mux(command === 5.U, stagedData, 0.U)
    }

    io.request.valid := phase === requesting
    io.request.bits.opcode := Mux(io.request.valid, opcode, 0.U)
    io.request.bits.address := Mux(io.request.valid, requestAddress, 0.U)
    io.request.bits.data := Mux(io.request.valid, requestData, 0.U)
    io.response.ready := phase === responding
    io.irq := (irqEnable & Cat(breakHit, failed, done)).orR

    when(io.pcValid) { lastPc := io.pc }
    when(io.request.fire) { phase := responding }
    when(io.response.fire) {
      phase := idle
      done := !io.response.bits.error
      failed := io.response.bits.error
      when(!io.response.bits.error && opcode === 4.U) { readData := io.response.bits.data }
    }

    val matched = breakEnabled && io.pcValid && io.pc === breakAddress
    val newBreak = matched && !breakSeen && !io.halted
    breakSeen := matched
    when(newBreak) {
      breakHit := true.B
      breakPending := true.B
    }
    when(io.halted || !breakEnabled) { breakPending := false.B }

    for (port <- (0 until 1).reverse) {
      val access = adapters(port).io.register
      val address = access.address
      val offset = (address - baseAddress.U(32.W)) & "hfffffffc".U
      val mask = ByteLanes.mask(access.lanes)
      val maskedData = access.data & mask
      val write = access.commit && access.write && mask.orR
      def merge(value: UInt): UInt = (value.pad(32) & ~mask) | maskedData
      def outside(window: BigInt): Bool = {
        require(baseAddress + window <= BigInt("4294967296"))
        address < baseAddress.U || offset >= window.U
      }

      val command = maskedData(7, 0)
      val commandWrite = offset === 0.U && command.orR
      val rejectCommand = phase =/= idle || command > 5.U || io.halted === (command === 1.U)
      val readOnly = offset === 16.U || offset === 32.U
      val status = Cat(breakHit, failed, done, io.halted, phase =/= idle)
      val value = MuxLookup(offset, 0.U(32.W))(Seq(
        4.U -> status, 8.U -> stagedAddress, 12.U -> stagedData, 16.U -> readData,
        20.U -> irqEnable, 24.U -> breakAddress, 28.U -> breakEnabled.asUInt, 32.U -> lastPc
      ))
      access.readData := value & mask
      access.response := Mux(outside(36), 3.U,
        Mux(access.write && mask.orR && (readOnly || commandWrite && rejectCommand), 2.U, 0.U))

      // Host commands take priority over an automatically queued halt.
      when(!io.halted && breakEnabled && phase === idle && (breakPending || newBreak)) {
        start(1.U)
        breakPending := false.B
      }
      when(write) {
        switch(offset) {
          is(0.U) {
            when(commandWrite) {
              start(command)
              when(newBreak) { breakPending := true.B }
            }
          }
          is(4.U) {
            when(maskedData(2)) { done := false.B }
            when(maskedData(3)) { failed := false.B }
            when(maskedData(4) && !newBreak) { breakHit := false.B }
          }
          is(8.U) { stagedAddress := merge(stagedAddress) }
          is(12.U) { stagedData := merge(stagedData) }
          is(20.U) { irqEnable := merge(irqEnable)(2, 0) }
          is(24.U) {
            val updated = merge(breakAddress)
            when(updated =/= breakAddress) {
              breakSeen := false.B
              breakPending := false.B
            }
            breakAddress := updated
          }
          is(28.U) { when(mask(0)) { breakEnabled := access.data(0) } }
        }
      }
    }
  }
}
