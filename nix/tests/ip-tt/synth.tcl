yosys -import

set top tt_um_asix_counter
set dir [file dirname [file normalize [info script]]]

read_liberty -overwrite -setattr liberty -lib $::env(LIB_FILE)
read_verilog [file join $dir rtl $top.v]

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
