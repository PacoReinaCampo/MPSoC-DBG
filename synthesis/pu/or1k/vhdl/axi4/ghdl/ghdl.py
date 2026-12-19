"""Check the generated VHDL and handle GHDL 1.0 netlist writer issues."""

from pathlib import Path
import re
import subprocess
import sys
import tempfile


def cpu_ports(match):
    # GHDL 1.0 emits only the first index of the three-dimensional array.
    name = match.group(1)
    word = name in ("cpu_data_i", "cpu_data_o", "cpu_addr_o")
    lines = []
    for n in range(8):
        port = f"{name}({n // 4}, {n // 2 % 2}, {n % 2})(0)"
        bits = f"{32 * n + 31} downto {32 * n}" if word else str(n)
        wire = f"wrap_{name}({bits})"
        lhs, rhs = (wire, port) if name.endswith("_i") else (port, wire)
        lines.append(f"  {lhs} <= {rhs};")
    return "\n".join(lines)


def normalize(text):
    # Emit the synchronizer before the register that instantiates it.
    units = re.split(r"(?=^library ieee;)", text, flags=re.M)
    units.sort(key=lambda unit: not re.search(r"^entity peripheral_dbg_pu_\w+_syncflop is", unit, re.M))
    text = "".join(units)

    # The FIFO output and its generated alias may have the same identifier.
    if text.count("signal rd_fifo_data_out :") == 2:
        text = re.sub(r"^  signal rd_fifo_data_out : .*?;\n", "", text, count=1, flags=re.M)
        text = re.sub(r"^  rd_fifo_data_out <= rd_fifo_n\d+;.*\n", "", text, flags=re.M)

    if "xyz_std_logic_matrix" in text and "cpu_data_i ( 1) ( 0)" in text:
        if "typwrap_cpu_data_i is std_logic_vector (255 downto 0)" not in text:
            raise ValueError("Unexpected CPU data width")
        text = re.sub(r"^  (?:wrap_)?(cpu_(?:addr_o|data_[io]|bp_i|ack_i|we_o|stb_o|stall_o)) .*?\( 1\).*;\n  (?:wrap_)?\1 .*?\( 0\).*;$",
                      cpu_ports, text, flags=re.M)

    # GHDL can place the SCM's DII_FLIT_ZERO declaration in the gateway.
    if "entity peripheral_dbg_soc_interface is" in text:
        tie = re.search(r'module_in => (n\d+_o),', text)
        if tie and f'constant {tie[1]} : std_logic_vector (17 downto 0) := "000000000000000000";' in text:
            text = text.replace(tie[0], "module_in => (others => '0'),", 1)

    return text


def main():
    ghdl, top, *packages = sys.argv[1:]
    netlist = Path("system.vhd")
    with tempfile.TemporaryDirectory(dir=".") as work:
        options = ["--std=08", "--workdir=" + work]
        analyze = [ghdl, "-a", *options, *packages, netlist]
        result = subprocess.run(analyze, stderr=subprocess.PIPE)
        if result.returncode:
            original = netlist.read_text()
            corrected = normalize(original)
            if original == corrected:
                sys.stderr.buffer.write(result.stderr)
                sys.exit(result.returncode)
            print("Applying GHDL netlist compatibility fixes and checking the result")
            netlist.write_text(corrected)
            subprocess.run(analyze, check=True)
        subprocess.run([ghdl, "-e", *options, top], check=True)


if __name__ == "__main__":
    main()
