-- Copyright (c) 2020-2024 by the author(s)                                      --
--                                                                               --
-- Permission is hereby granted, free of charge, to any person obtaining a copy  --
-- of this software and associated documentation files (the "Software"), to deal --
-- in the Software without restriction, including without limitation the rights  --
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     --
-- copies of the Software, and to permit persons to whom the Software is         --
-- furnished to do so, subject to the following conditions:                      --
--                                                                               --
-- The above copyright notice and this permission notice shall be included in    --
-- all copies or substantial portions of the Software.                           --
--                                                                               --
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    --
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      --
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   --
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        --
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, --
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     --
-- THE SOFTWARE.                                                                 --
--                                                                               --
-- ============================================================================= --
-- Author(s):                                                                    --
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           --
--                                                                               --

with Interfaces; use Interfaces;

package body Peripheral_Design is
   subtype Wide is Unsigned_64;

   --  Translate a byte address to its aligned register or RAM word offset.
   function Decode (Device : Model; Address : Word) return Word is
      Offset : Word;
   begin
      if Address < Device.Config.Base_Address or else
        Wide (Address - Device.Config.Base_Address) >= Device.Window
      then
         raise Decode_Error;
      end if;
      Offset := (Address - Device.Config.Base_Address) and not 3;

      return Offset;
   end Decode;

   function Byte_Mask (Lanes : Word) return Word is
      Mask : Word := 0;
   begin
      if Lanes > 15 then
         raise Access_Error;
      end if;
      for Lane in 0 .. 3 loop
         if (Lanes and Shift_Left (1, Lane)) /= 0 then
            Mask := Mask or Shift_Left (255, 8 * Lane);
         end if;
      end loop;
      return Mask;
   end Byte_Mask;

   function Merge (Old_Value, Data, Mask : Word) return Word is
     ((Old_Value and not Mask) or (Data and Mask));

   function Bit (Enabled : Boolean; Position : Natural := 0) return Word is
     (Shift_Left (Word (Boolean'Pos (Enabled)), Position));

   --  Capture the command payload once, so it remains stable during a stall.
   procedure Start_Command (Core : in out Core_State; Opcode : Word) is
   begin
      Core.Phase := Request;
      Core.Opcode := Opcode;
      Core.Done := False;
      Core.Failed := False;
      Core.Request_Addr := (if Opcode in 4 | 5 then Core.Address_Stage else 0);
      Core.Request_Data := (if Opcode = 5 then Core.Data_Stage else 0);
   end Start_Command;

   procedure Reset_Core (Device : in out Model) is
   begin
      Device.Core := (others => <>);
   end Reset_Core;

   procedure Initialize (Device : in out Model; Config : Configuration := (others => <>))
   is
      Window : constant Wide := 36;
   begin
      if Config.Base_Address mod 4 /= 0 or Wide (Config.Base_Address) + Window > 32768 then
         raise Constraint_Error with "invalid peripheral address window";
      end if;

      Device := (Config => Config, Window => Window, others => <>);
      Device.Port := (others => <>);
      Reset_Core (Device);
   end Initialize;

   function Read_Register
     (Device : in out Model; Offset, Lanes : Word; Commit : Boolean) return Word
   is
      pragma Unreferenced (Lanes);
      pragma Unreferenced (Commit);

   begin
      case Offset is
         when Reg_Command       => return 0;
         when Reg_Status        => return Bit (Device.Core.Phase /= Idle) or
             Bit (Device.Core.Halted, 1) or Bit (Device.Core.Done, 2) or
             Bit (Device.Core.Failed, 3) or Bit (Device.Core.Break_Hit, 4);
         when Reg_Address       => return Device.Core.Address_Stage;
         when Reg_Write_Data    => return Device.Core.Data_Stage;
         when Reg_Read_Data     => return Device.Core.Read_Data;
         when Reg_IRQ_Enable    => return Device.Core.IRQ_Enable;
         when Reg_Break_Address => return Device.Core.Break_Address;
         when Reg_Break_Control => return Bit (Device.Core.Break_Enabled);
         when Reg_PC            => return Device.Core.Last_PC;
         when others           => raise Decode_Error;
      end case;
   end Read_Register;

   procedure Write_Register (Device : in out Model; Offset, Data, Mask : Word) is

      Value : constant Word := Merge
        (Read_Register (Device, Offset, 15, False), Data, Mask);
      Opcode : constant Word := Value and 255;
      Clear : constant Word := Data and Mask;
   begin
      case Offset is
         when Reg_Command =>
            if Opcode /= 0 then
               if Device.Core.Phase /= Idle or Opcode > 5 or
                 Device.Core.Halted = (Opcode = 1)
               then
                  raise Access_Error;
               end if;
               Start_Command (Device.Core, Opcode);
            end if;
         when Reg_Status =>
            Device.Core.Done := Device.Core.Done and (Clear and 4) = 0;
            Device.Core.Failed := Device.Core.Failed and (Clear and 8) = 0;
            Device.Core.Break_Hit := Device.Core.Break_Hit and (Clear and 16) = 0;
         when Reg_Address =>
            Device.Core.Address_Stage := Value;
         when Reg_Write_Data =>
            Device.Core.Data_Stage := Value;
         when Reg_IRQ_Enable =>
            Device.Core.IRQ_Enable := Value and 7;
         when Reg_Break_Address =>
            if Value /= Device.Core.Break_Address then
               Device.Core.Break_Seen := False;
               Device.Core.Break_Pending := False;
            end if;
            Device.Core.Break_Address := Value;
         when Reg_Break_Control =>
            Device.Core.Break_Enabled := (Value and 1) /= 0;
         when others =>
            raise Access_Error;
      end case;
   end Write_Register;

   function Access_Read
     (Device : in out Model; Address, Lanes : Word; Commit : Boolean := True) return Word
   is
      Offset : constant Word := Decode (Device, Address);
   begin
      if Lanes = 0 then
         return 0;
      end if;
      return Read_Register (Device, Offset, Lanes, Commit) and Byte_Mask (Lanes);
   end Access_Read;

   procedure Access_Write
     (Device : in out Model; Port_State : in out Peripheral_Design.Port_State;
      Address, Data, Lanes : Word)
   is
      pragma Unreferenced (Port_State);
      Offset : constant Word := Decode (Device, Address);
      Mask : constant Word := Byte_Mask (Lanes);
   begin
      if Mask /= 0 then
         Write_Register (Device, Offset, Data, Mask);
      end if;
   end Access_Write;

   procedure Tick_Bus
     (Device : in out Model; Port_State : in out Peripheral_Design.Port_State;
      Signals : Bus_Input; Reply : out Bus_Output)
   is
      Address : Word;
      Value : Word;
   begin
      Reply := (others => <>);
      --  PER_ADDR addresses halfwords. Save the upper half on a lower-half
      --  read so both halves observe the same word even if it changes.
      if Signals.Per_En then
         begin
            if Signals.Per_Addr > 16#3FFF# then
               raise Decode_Error;
            end if;
            Address := Shift_Left (Signals.Per_Addr, 1);
            if Signals.Per_We > 3 or Signals.Per_Din > 16#FFFF# then
               raise Access_Error;
            end if;
            if Signals.Per_We /= 0 then
               Port_State.Snapshot_Valid := False;
               if (Address and 2) = 0 then
                  Access_Write (Device, Port_State, Address, Signals.Per_Din, Signals.Per_We);
               else
                  Access_Write (Device, Port_State, Address,
                                Shift_Left (Signals.Per_Din, 16),
                                Shift_Left (Signals.Per_We, 2));
               end if;
            elsif (Address and 2) = 0 then
               Value := Access_Read (Device, Address, 15);
               Reply.Per_Dout := Value and 16#FFFF#;
               Port_State.Snapshot_Valid := True;
               Port_State.Snapshot_Address := Address;
               Port_State.Snapshot_High := Shift_Right (Value, 16);
            else
               if Port_State.Snapshot_Valid and
                 Port_State.Snapshot_Address = Address - 2
               then
                  Reply.Per_Dout := Port_State.Snapshot_High;
               else
                  Reply.Per_Dout :=
                    Shift_Right (Access_Read (Device, Address, 15, Commit => False), 16);
               end if;
               Port_State.Snapshot_Valid := False;
            end if;
         exception
            when Decode_Error =>
               null;  --  A different peripheral may own this address.
            when Access_Error =>
               Reply.Access_Fault := True;
         end;
      end if;
   end Tick_Bus;

   procedure Advance_Core (Device : in out Model; Inputs : Core_Input; Outputs : Core_Output) is
      Match : Boolean;

   begin
      if Inputs.PC_Valid then
         Device.Core.Last_PC := Inputs.PC;
      end if;
      if Outputs.Request_Valid and Inputs.Request_Ready then
         Device.Core.Phase := Response;
      elsif Outputs.Response_Ready and Inputs.Response_Valid then
         Device.Core.Phase := Idle;
         Device.Core.Failed := Inputs.Response_Error;
         Device.Core.Done := not Inputs.Response_Error;
         if Device.Core.Done and Device.Core.Opcode = 4 then
            Device.Core.Read_Data := Inputs.Response_Data;
         end if;
      end if;

      --  Raise one breakpoint per match and prioritize an accepted host command.
      Match := Device.Core.Break_Enabled and Inputs.PC_Valid and
        Inputs.PC = Device.Core.Break_Address;
      if not Inputs.Halted and Match and not Device.Core.Break_Seen then
         Device.Core.Break_Hit := True;
         Device.Core.Break_Pending := True;
      end if;
      Device.Core.Break_Seen := Match;
      if Inputs.Halted or not Device.Core.Break_Enabled then
         Device.Core.Break_Pending := False;
      elsif not Outputs.Request_Valid and not Outputs.Response_Ready and
        Device.Core.Phase = Idle and Device.Core.Break_Pending
      then
         Device.Core.Break_Pending := False;
         Start_Command (Device.Core, 1);
      end if;
   end Advance_Core;
   procedure Tick
     (Device  : in out Model;
      Signals : Bus_Input;
      Inputs  : Core_Input;
      Reply   : out Bus_Output;
      Outputs : out Core_Output)
   is
      Port_Copy : Port_State := Device.Port;
   begin
      Outputs := (others => <>);
      if Signals.Puc_Rst then
         Device.Port := (others => <>);
         Reset_Core (Device);
         Reply := (others => <>);

         return;
      end if;

      Device.Core.Halted := Inputs.Halted;
      Outputs.IRQ := (Device.Core.IRQ_Enable and
        (Bit (Device.Core.Done) or Bit (Device.Core.Failed, 1) or
         Bit (Device.Core.Break_Hit, 2))) /= 0;
      Outputs.Request_Valid := Device.Core.Phase = Request;
      Outputs.Response_Ready := Device.Core.Phase = Response;
      if Outputs.Request_Valid then
         Outputs.Opcode := Device.Core.Opcode;
         Outputs.Address := Device.Core.Request_Addr;
         Outputs.Write_Data := Device.Core.Request_Data;
      end if;
      Tick_Bus (Device, Port_Copy, Signals, Reply);
      Device.Port := Port_Copy;
      Advance_Core (Device, Inputs, Outputs);
   end Tick;

end Peripheral_Design;
