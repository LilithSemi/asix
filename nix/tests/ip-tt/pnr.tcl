set top tt_um_asix_counter
set cell_prefix gf180mcu_fd_sc_mcu7t5v0

read_lef $::env(TECH_LEF)
foreach lef [glob $::env(CELL_LEF_DIR)/*.lef] { read_lef $lef }
read_liberty $::env(LIB_FILE)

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

# The template holds the pins of the tile. read_def updates the pins of the design in place.
read_def -floorplan_initialize $::env(DEF_TEMPLATE)

# The core leaves one row at the top and bottom and six sites at the sides for the pins.
lassign $::env(DIE_AREA) dx0 dy0 dx1 dy1
set row_h 3.92
set site_w 0.56
initialize_floorplan \
  -die_area $::env(DIE_AREA) \
  -core_area [list [expr $dx0 + 6 * $site_w] [expr $dy0 + $row_h] \
    [expr $dx1 - 6 * $site_w] [expr $dy1 - $row_h]] \
  -site $::env(SITE_NAME)
make_tracks

foreach name [array names ::env LAYER_ADJ_*] {
  set_global_routing_layer_adjustment [string range $name 10 end] $::env($name)
}

add_global_connection -net $::env(POWER_NET) -pin_pattern {^VDD$} -power
add_global_connection -net $::env(POWER_NET) -pin_pattern {^VNW$} -power
add_global_connection -net $::env(GROUND_NET) -pin_pattern {^VSS$} -ground
add_global_connection -net $::env(GROUND_NET) -pin_pattern {^VPW$} -ground
global_connect

tapcell -distance 20 \
  -tapcell_master ${cell_prefix}__filltie \
  -endcap_master ${cell_prefix}__endcap
global_connect

set_voltage_domain -name CORE -power $::env(POWER_NET) -ground $::env(GROUND_NET)
define_pdn_grid -name stdcell -voltage_domains CORE -pins [list $::env(POWER_PIN_LAYER)]
add_pdn_stripe -grid stdcell -layer Metal1 -width 0.6 -followpins
add_pdn_stripe -grid stdcell -layer $::env(POWER_PIN_LAYER) -width 1.6 -pitch 38.87 \
  -offset 10 -spacing 1.7 -starts_with POWER
add_pdn_connect -grid stdcell -layers [list Metal1 $::env(POWER_PIN_LAYER)]
pdngen

set_placement_padding -global -left 1 -right 1
global_placement -density $::env(PLACEMENT_DENSITY)
detailed_placement
check_placement

estimate_parasitics -placement
clock_tree_synthesis \
  -root_buf ${cell_prefix}__clkbuf_16 \
  -buf_list [list ${cell_prefix}__clkbuf_2 ${cell_prefix}__clkbuf_4 ${cell_prefix}__clkbuf_8]
set_propagated_clock [all_clocks]
detailed_placement

set_routing_layers -signal Metal2-Metal4 -clock Metal2-Metal4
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
