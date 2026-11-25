yosys -import

set top chip_top
set dir [file dirname [file normalize [info script]]]
set sram $::env(SRAM_LIB_NAME)__sram64x8m8wm1

read_liberty -overwrite -setattr liberty -lib $::env(LIB_FILE)
read_verilog -lib $::env(SRAM_DIR)/verilog/${sram}__blackbox_pp.v
read_verilog -lib $::env(IO_DIR)/verilog/$::env(IO_LIB_NAME)__blackbox.v
read_verilog [file join $dir rtl lvs_demo.v]
read_verilog [file join $dir rtl chip_top.v]

synth -top $top -flatten
opt_clean -purge
dfflibmap -liberty $::env(LIB_FILE)
abc -liberty $::env(LIB_FILE)
setundef -zero
hilomap \
  -hicell gf180mcu_fd_sc_mcu7t5v0__tieh Z \
  -locell gf180mcu_fd_sc_mcu7t5v0__tiel ZN
opt_clean -purge
splitnets
insbuf -buf gf180mcu_fd_sc_mcu7t5v0__buf_1 I Z
check
stat -liberty $::env(LIB_FILE)

write_verilog -noattr -noexpr -nohex -nodec ${top}_synth.v
