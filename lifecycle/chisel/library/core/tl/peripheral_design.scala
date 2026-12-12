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

package lifecycle.dbg.tl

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

class BusPort(val idWidth: Int = 4) extends Bundle {
  val a_valid = Input(Bool())
  val a_opcode = Input(UInt(3.W))
  val a_param = Input(UInt(3.W))
  val a_size = Input(UInt(3.W))
  val a_source = Input(UInt(idWidth.W))
  val a_address = Input(UInt(32.W))
  val a_mask = Input(UInt(4.W))
  val a_data = Input(UInt(32.W))
  val a_corrupt = Input(Bool())
  val d_ready = Input(Bool())
  val a_ready = Output(Bool())
  val d_valid = Output(Bool())
  val d_opcode = Output(UInt(3.W))
  val d_param = Output(UInt(2.W))
  val d_size = Output(UInt(3.W))
  val d_source = Output(UInt(idWidth.W))
  val d_sink = Output(UInt(1.W))
  val d_denied = Output(Bool())
  val d_data = Output(UInt(32.W))
  val d_corrupt = Output(Bool())
}

// A single protocol endpoint. Chisel reset clears pending bus transactions.
class BusAdapter(idWidth: Int = 4) extends Module {
  require(idWidth >= 1 && idWidth <= 16)
  val io = IO(new Bundle {
    val bus = new BusPort(idWidth)
    val register = new RegisterAccess
  })
  // Validate an A beat and hold the D payload unchanged until D is accepted.
  val pending = RegInit(false.B)
  val savedOpcode = RegInit(0.U(3.W))
  val savedSize = RegInit(0.U(3.W))
  val savedSource = RegInit(0.U(idWidth.W))
  val savedData = RegInit(0.U(32.W))
  val denied = RegInit(false.B)
  val read = io.bus.a_opcode === 4.U
  val full = io.bus.a_opcode === 0.U
  val partial = io.bus.a_opcode === 1.U
  val lanes = ByteLanes.select(io.bus.a_address, io.bus.a_size)
  val valid = ByteLanes.aligned(io.bus.a_address, io.bus.a_size) && !io.bus.a_corrupt &&
    io.bus.a_param === 0.U && ((read || full) && io.bus.a_mask === lanes ||
      partial && (io.bus.a_mask & ~lanes) === 0.U)
  val accept = io.bus.a_valid && io.bus.a_ready

  io.register.active := accept && valid
  io.register.commit := io.register.active && io.register.response === 0.U
  io.register.write := !read
  io.register.address := io.bus.a_address
  io.register.data := io.bus.a_data
  io.register.lanes := io.bus.a_mask
  io.bus.a_ready := !pending && !reset.asBool
  io.bus.d_valid := pending && !reset.asBool
  io.bus.d_opcode := Mux(pending, savedOpcode, 0.U)
  io.bus.d_size := Mux(pending, savedSize, 0.U)
  io.bus.d_source := Mux(pending, savedSource, 0.U)
  io.bus.d_data := Mux(pending, savedData, 0.U)
  io.bus.d_denied := pending && denied
  io.bus.d_corrupt := pending && denied && savedOpcode === 1.U
  io.bus.d_param := 0.U
  io.bus.d_sink := 0.U

  when(io.bus.d_ready && io.bus.d_valid) { pending := false.B }
  when(accept) {
    val failed = !valid || io.register.response =/= 0.U
    pending := true.B
    savedOpcode := read.asUInt
    savedSize := io.bus.a_size
    savedSource := io.bus.a_source
    savedData := Mux(read && !failed, io.register.readData, 0.U)
    denied := failed
  }
}

// Bus reset clears protocol and peripheral state. RAM contents survive bus reset.
class PeripheralDesign(baseAddress: BigInt = 0, idWidth: Int = 4) extends Module {
  require(baseAddress >= 0 && baseAddress % 4 == 0 && baseAddress < BigInt("4294967296"))
  val io = IO(new Bundle {
    val busReset = Input(Bool())
    val bus = Vec(1, new BusPort(idWidth))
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
  val adapters = Seq.fill(1)(withReset(activeReset) { Module(new BusAdapter(idWidth)) })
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
