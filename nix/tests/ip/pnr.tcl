set top lvs_demo
source [file join [file dirname [file normalize [info script]]] config.tcl]
set sram $::env(SRAM_LIB_NAME)__sram64x8m8wm1
set cell_prefix gf180mcu_fd_sc_mcu7t5v0

read_lef $::env(TECH_LEF)
foreach lef [glob $::env(CELL_LEF_DIR)/*.lef] { read_lef $lef }
if { $with_sram } { read_lef $::env(SRAM_DIR)/lef/$sram.lef }
read_liberty $::env(LIB_FILE)
if { $with_sram } { read_liberty $::env(SRAM_DIR)/lib/${sram}__$::env(LIB_CORNER).lib }

read_verilog $::env(SYNTH_V)
link_design $top
read_sdc $::env(SDC_FILE)

if { [info exists ::env(RC_TCL)] } {
  set rc_fh [open $::env(RC_TCL)]
  puts [read $rc_fh]
  close $rc_fh
  source $::env(RC_TCL)
} else {
  set_wire_rc -layer Metal2
}

set die $::env(DIE_AREA)
lassign $die dx0 dy0 dx1 dy1
set halo $::env(MACRO_HALO)

# The core is a block in the middle of the PnR die. It holds the logic and the SRAM.
set block [ord::get_db_block]
set dbu [$block getDbUnitsPerMicron]
set logic_area 0.0
foreach inst [$block getInsts] {
  set master [$inst getMaster]
  if { ![$master isBlock] } {
    set logic_area [expr $logic_area + double([$master getWidth]) * [$master getHeight] / $dbu / $dbu]
  }
}
set logic_side [expr max(80.0, sqrt($logic_area / $::env(UTILIZATION)))]
set core_w $logic_side
set core_h $logic_side
if { $with_sram } {
  set sram_master [[ord::get_db] findMaster $sram]
  set sram_w [expr [$sram_master getWidth] / double($dbu)]
  set sram_h [expr [$sram_master getHeight] / double($dbu)]
  set core_w [expr $sram_w + 2 * $halo + $logic_side]
  set core_h [expr max($sram_h + 2 * $halo, $logic_side)]
}
set cx0 [expr int(($dx0 + $dx1 - $core_w) / 2)]
set cy0 [expr int(($dy0 + $dy1 - $core_h) / 2)]
initialize_floorplan \
  -die_area $die \
  -core_area [list $cx0 $cy0 [expr $cx0 + ceil($core_w)] [expr $cy0 + ceil($core_h)]] \
  -site $::env(SITE_NAME)
make_tracks

foreach name [array names ::env LAYER_ADJ_*] {
  set_global_routing_layer_adjustment [string range $name 10 end] $::env($name)
}

# The SRAM signal pins face the bottom edge, so the macro sits at the bottom left of the core.
if { $with_sram } {
  place_macro -macro_name u_sram -location [list [expr $cx0 + $halo] [expr $cy0 + $halo]] \
    -orientation R0
  cut_rows -halo_width_x $halo -halo_width_y $halo
}

add_global_connection -net VDD -pin_pattern {^VDD$} -power
add_global_connection -net VDD -pin_pattern {^VNW$} -power
add_global_connection -net VSS -pin_pattern {^VSS$} -ground
add_global_connection -net VSS -pin_pattern {^VPW$} -ground
global_connect

tapcell -distance 20 \
  -tapcell_master ${cell_prefix}__filltie \
  -endcap_master ${cell_prefix}__endcap
global_connect

set_voltage_domain -name CORE -power VDD -ground VSS
define_pdn_grid -name stdcell -voltage_domains CORE -pins {Metal4 Metal5}
add_pdn_stripe -grid stdcell -layer Metal1 -width 0.6 -followpins
add_pdn_stripe -grid stdcell -layer Metal4 -width 1.6 -pitch 40 \
  -offset 10 -spacing 1.7 -starts_with POWER
add_pdn_stripe -grid stdcell -layer Metal5 -width 1.6 -pitch 153.18 \
  -offset 16.65 -spacing 1.7 -starts_with POWER
add_pdn_connect -grid stdcell -layers {Metal1 Metal4}
add_pdn_connect -grid stdcell -layers {Metal4 Metal5}

if { $with_sram } {
  define_pdn_grid -name sram -macro -instances u_sram -voltage_domains CORE \
    -grid_over_boundary
  add_pdn_connect -grid sram -layers {Metal3 Metal4}
}
pdngen

set_placement_padding -global -left 1 -right 1
global_placement -density $::env(PLACEMENT_DENSITY) -skip_io
# The pins sit on the bottom edge, next to the SRAM pins.
set_io_pin_constraint -direction input -region bottom:*
set_io_pin_constraint -direction output -region bottom:*
place_pins -hor_layers Metal3 -ver_layers Metal2
global_placement -density $::env(PLACEMENT_DENSITY)
detailed_placement
check_placement

estimate_parasitics -placement
clock_tree_synthesis \
  -root_buf ${cell_prefix}__clkbuf_16 \
  -buf_list [list ${cell_prefix}__clkbuf_2 ${cell_prefix}__clkbuf_4 ${cell_prefix}__clkbuf_8]
set_propagated_clock [all_clocks]
detailed_placement

set_routing_layers -signal Metal2-Metal5 -clock Metal2-Metal5
global_route -congestion_iterations 50 -allow_congestion
set diode ${cell_prefix}__antenna
repair_antennas $diode -iterations 3 -ratio_margin 10 -allow_congestion
estimate_parasitics -global_routing
detailed_route -droute_end_iter $::env(DROUTE_END_ITER)
for { set i 0 } { $i < 3 && [check_antennas] } { incr i } {
  if { ![repair_antennas $diode -ratio_margin 10 -allow_congestion] } { break }
  detailed_route -droute_end_iter $::env(DROUTE_END_ITER)
}
check_antennas

filler_placement [list ${cell_prefix}__fillcap_* ${cell_prefix}__fill_*]
check_placement
global_connect

estimate_parasitics -global_routing
report_checks -path_delay max -format full > timing.rpt
report_design_area > area.rpt
report_power > power.rpt
report_design_area
report_checks -path_delay max
report_wns
report_tns

write_def ${top}_final.def
write_verilog ${top}_final.v
write_verilog -include_pwr_gnd ${top}_final_pwr.v
