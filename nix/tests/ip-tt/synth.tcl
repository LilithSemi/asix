yosys -import

set top tt_um_asix_counter
set dir [file dirname [file normalize [info script]]]
source [file join $dir cells.tcl]

read_liberty -overwrite -setattr liberty -lib $::env(LIB_FILE)
read_verilog [file join $dir rtl $top.v]

set dont_use_args {}
foreach cell $dont_use { lappend dont_use_args -dont_use $cell }

synth -top $top -flatten
opt_clean -purge
dfflibmap -liberty $::env(LIB_FILE)
abc -liberty $::env(LIB_FILE) {*}$dont_use_args
setundef -zero
hilomap -singleton \
  -hicell $tie_hi_cell $tie_hi_pin \
  -locell $tie_lo_cell $tie_lo_pin
opt_clean -purge
splitnets
insbuf -buf $buffer_cell $buffer_in $buffer_out
check
stat -liberty $::env(LIB_FILE)

write_verilog -noattr -noexpr -nohex -nodec ${top}_synth.v
