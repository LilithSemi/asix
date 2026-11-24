yosys -import

set top lvs_demo
source [file join [file dirname [file normalize [info script]]] config.tcl]
set rtl [file join [file dirname [file normalize [info script]]] rtl lvs_demo.v]
set sram $::env(SRAM_LIB_NAME)__sram64x8m8wm1

read_liberty -overwrite -setattr liberty -lib $::env(LIB_FILE)
read_verilog -lib $::env(SRAM_DIR)/verilog/${sram}__blackbox_pp.v
if { $with_sram } {
  read_verilog $rtl
} else {
  read_verilog -DNO_SRAM $rtl
}

synth -top $top -flatten
opt_clean -purge
dfflibmap -liberty $::env(LIB_FILE)
abc -liberty $::env(LIB_FILE)
setundef -zero
hilomap -singleton \
  -hicell gf180mcu_fd_sc_mcu7t5v0__tieh Z \
  -locell gf180mcu_fd_sc_mcu7t5v0__tiel ZN
opt_clean -purge
splitnets
insbuf -buf gf180mcu_fd_sc_mcu7t5v0__buf_1 I Z
check
stat -liberty $::env(LIB_FILE)

write_verilog -noattr -noexpr -nohex -nodec ${top}_synth.v
