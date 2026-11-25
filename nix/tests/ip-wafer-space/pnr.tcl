set top chip_top
set cell_prefix gf180mcu_fd_sc_mcu7t5v0
set sram $::env(SRAM_LIB_NAME)__sram64x8m8wm1

# The pad cell names, sites, fillers and I/O terminals come from the PDK pad configuration.
set io_pdk_dir [file dirname [file dirname $::env(IO_DIR)]]
set ::env(PDK) [file tail $io_pdk_dir]
set ::env(PDK_ROOT) [file dirname $io_pdk_dir]
set ::env(PAD_CELL_LIBRARY) $::env(IO_LIB_NAME)
source $io_pdk_dir/libs.tech/librelane/$::env(IO_LIB_NAME)/config.tcl

read_lef $::env(TECH_LEF)
dict for {site size} $::env(PAD_FAKE_SITES) {
  lassign [split $size ","] site_w site_h
  make_fake_io_site -name $site -width [string trim $site_w] -height [string trim $site_h]
}
foreach lef [glob $::env(CELL_LEF_DIR)/*.lef] { read_lef $lef }
foreach lef [glob $::env(IO_DIR)/lef/$::env(IO_LIB_NAME)__*.lef] { read_lef $lef }
read_lef $::env(SRAM_DIR)/lef/$sram.lef
read_liberty $::env(LIB_FILE)
read_liberty $::env(SRAM_DIR)/lib/${sram}__$::env(LIB_CORNER).lib
read_liberty $::env(IO_DIR)/lib/$::env(IO_LIB_NAME)__$::env(LIB_CORNER).lib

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

# The PDN ring and the pad ring set the size of the core.
set ring_offset 6
set ring_width 25
set ring_space 1.7
set pad_clearance 30
# The SRAM sits above the core edge by this much. The antenna repair needs free sites below the pins.
set sram_lift 40

set block [ord::get_db_block]
set dbu [$block getDbUnitsPerMicron]

set pads(south) {
  clk_pad rst_n_pad dvss_pad_0 dvdd_pad_0
  bidir_pad_0 bidir_pad_1 bidir_pad_2 bidir_pad_3 bidir_pad_4 bidir_pad_5 bidir_pad_6
}
set pads(east) {
  bidir_pad_7 bidir_pad_8 bidir_pad_9 bidir_pad_10 bidir_pad_11 bidir_pad_12 bidir_pad_13 bidir_pad_14
  dvss_pad_1 dvdd_pad_1
  bidir_pad_15 bidir_pad_16 bidir_pad_17 bidir_pad_18 bidir_pad_19 bidir_pad_20 bidir_pad_21
}
set pads(north) {
  analog_pad_3 analog_pad_2 dvss_pad_2 dvdd_pad_2 analog_pad_1 analog_pad_0
  bidir_pad_26 bidir_pad_25 bidir_pad_24 bidir_pad_23 bidir_pad_22
}
set pads(west) {
  bidir_pad_37 bidir_pad_36 bidir_pad_35 bidir_pad_34 bidir_pad_33 bidir_pad_32
  bidir_pad_31 bidir_pad_30 bidir_pad_29 bidir_pad_28 bidir_pad_27
  input_pad_3 input_pad_2 vss_pad_0 vdd_pad_0 input_pad_1 input_pad_0
}
set corner_site [pad::find_site $::env(PAD_CORNER_SITE_NAME)]
set corner_w [expr double([$corner_site getWidth]) / $dbu]
set corner_h [expr double([$corner_site getHeight]) / $dbu]

# Each side centers its pads. The gap between two pads is a whole number of micrometers,
# which puts the pads where the wafer.space pad mask has them. Filler cells close the gaps.
# The formula matches the mask of the 0p5x0p5 slot only. Check the other slots with CheckPadMask.
# The result is a list of pad name, start and width along the side.
proc pad_slots { side } {
  global pads block dbu dx0 dy0 dx1 dy1 corner_w corner_h
  set horizontal [expr {$side eq "south" || $side eq "north"}]
  set side_len [expr {$horizontal ? ($dx1 - $dx0) - 2 * $corner_w : ($dy1 - $dy0) - 2 * $corner_h}]
  set pad_sum 0.0
  foreach name $pads($side) {
    set pad_sum [expr $pad_sum + [[[$block findInst $name] getMaster] getWidth] / double($dbu)]
  }
  if { $pad_sum > $side_len } {
    puts stderr "The pads of the $side side are wider than the side"
    exit 1
  }
  set free [expr $side_len - $pad_sum]
  set gap [expr floor($free / ([llength $pads($side)] + 1))]
  set start [expr ($free - $gap * ([llength $pads($side)] - 1)) / 2]
  set origin [expr {$horizontal ? $dx0 : $dy0}]
  set pos [expr $origin + $start + [expr {$horizontal ? $corner_w : $corner_h}]]
  set slots {}
  foreach name $pads($side) {
    set w [expr [[[$block findInst $name] getMaster] getWidth] / double($dbu)]
    lappend slots [list $name $pos $w]
    set pos [expr $pos + $gap + $w]
  }
  return $slots
}

# The core starts at the inner edge of the pad ring. The PDN ring sits between the pad cells and
# the core, so the straps from the power pads to the ring stay short.
set ring_extent [expr $ring_offset + 2 * $ring_width + $ring_space]
set cx0 [expr int(ceil($dx0 + $corner_w + $ring_extent + $pad_clearance))]
set cy0 [expr int(ceil($dy0 + $corner_h + $ring_extent + $pad_clearance))]
set cx1 [expr int(floor($dx1 - $corner_w - $ring_extent - $pad_clearance))]
set cy1 [expr int(floor($dy1 - $corner_h - $ring_extent - $pad_clearance))]

set power_masters [list $::env(IO_LIB_NAME)__dvdd $::env(IO_LIB_NAME)__dvss]
foreach side {south east north west} {
  foreach slot [pad_slots $side] {
    lassign $slot name pos w
    if { [[[$block findInst $name] getMaster] getName] ni $power_masters } continue
    if { $side eq "south" || $side eq "north" } {
      lassign [list $cx0 $cx1] lo hi
    } else {
      lassign [list $cy0 $cy1] lo hi
    }
    if { $pos < $lo - $ring_extent || $pos + $w > $hi + $ring_extent } {
      puts stderr "The power ring does not span the pad $name"
      exit 1
    }
  }
}

set sram_master [[ord::get_db] findMaster $sram]
set sram_w [expr [$sram_master getWidth] / double($dbu)]
set sram_h [expr [$sram_master getHeight] / double($dbu)]
if { $cx0 + $halo + $sram_w + $halo > $cx1 || $cy0 + $halo + $sram_lift + $sram_h + $halo > $cy1 } {
  puts stderr "The SRAM does not fit in the core"
  exit 1
}
initialize_floorplan \
  -die_area $die \
  -core_area [list $cx0 $cy0 $cx1 $cy1] \
  -site $::env(SITE_NAME)
make_tracks

foreach name [array names ::env LAYER_ADJ_*] {
  set_global_routing_layer_adjustment [string range $name 10 end] $::env($name)
}

# The pad cells tie the I/O and core supplies together. Both pin names join the same nets.
add_global_connection -net VDD -pin_pattern {^VDD$} -power
add_global_connection -net VDD -pin_pattern {^VNW$} -power
add_global_connection -net VDD -pin_pattern {^DVDD$} -power
add_global_connection -net VSS -pin_pattern {^VSS$} -ground
add_global_connection -net VSS -pin_pattern {^VPW$} -ground
add_global_connection -net VSS -pin_pattern {^DVSS$} -ground
global_connect

# Pad ring. The PnR die edge is the outer edge of the pad cells, so the sites have no offset.
make_io_sites \
  -horizontal_site $::env(PAD_SITE_NAME) \
  -vertical_site $::env(PAD_SITE_NAME) \
  -corner_site $::env(PAD_CORNER_SITE_NAME) \
  -offset 0

foreach side {south east north west} {
  foreach slot [pad_slots $side] {
    lassign $slot name pos w
    set master [[[$block findInst $name] getMaster] getName]
    place_pad -row IO_[string toupper $side] -location $pos $name -master $master
  }
}
place_corners $::env(PAD_CORNER)
foreach side {north south west east} {
  place_io_fill -row IO_[string toupper $side] {*}$::env(PAD_FILLERS)
}
connect_by_abutment
foreach side {south east north west} {
  foreach name $pads($side) {
    set master [[[$block findInst $name] getMaster] getName]
    foreach master_pin $::env(PAD_PLACE_IO_TERMINALS) {
      lassign [split $master_pin /] terminal_master terminal_pin
      if { $master eq $terminal_master } {
        place_io_terminals $name/$terminal_pin
        break
      }
    }
  }
}
remove_io_rows

# The SRAM signal pins face the bottom edge, so the macro sits at the bottom left of the core. It sits
# above the core edge by sram_lift.
foreach inst [$block getInsts] {
  if { [[$inst getMaster] getName] eq $sram } { set sram_inst [$inst getName] }
}
place_macro -macro_name $sram_inst -location [list [expr $cx0 + $halo] [expr $cy0 + $halo + $sram_lift]] \
  -orientation R0
cut_rows -halo_width_x $halo -halo_width_y $halo

tapcell -distance 20 \
  -tapcell_master ${cell_prefix}__filltie \
  -endcap_master ${cell_prefix}__endcap
global_connect

set_voltage_domain -name CORE -power VDD -ground VSS
define_pdn_grid -name stdcell -voltage_domains CORE -pins {Metal4 Metal5}
add_pdn_stripe -grid stdcell -layer Metal1 -width 0.6 -followpins
add_pdn_stripe -grid stdcell -layer Metal4 -width 1.6 -pitch 40 \
  -offset 10 -spacing 1.7 -starts_with POWER -extend_to_core_ring
# Pitch and offset of Metal5 are PDN_HPITCH and PDN_HOFFSET of the PDK LibreLane config.
add_pdn_stripe -grid stdcell -layer Metal5 -width 1.6 -pitch 153.18 \
  -offset 16.65 -spacing 1.7 -starts_with POWER -extend_to_core_ring
add_pdn_ring -grid stdcell -layers {Metal4 Metal3} -widths [list $ring_width $ring_width] \
  -spacings [list $ring_space $ring_space] -core_offset [list $ring_offset $ring_offset] \
  -connect_to_pads -connect_to_pad_layers Metal2
add_pdn_connect -grid stdcell -layers {Metal1 Metal4}
add_pdn_connect -grid stdcell -layers {Metal4 Metal5}
add_pdn_connect -grid stdcell -layers {Metal4 Metal3}
add_pdn_connect -grid stdcell -layers {Metal4 Metal2}
add_pdn_connect -grid stdcell -layers {Metal3 Metal2}

define_pdn_grid -name sram -macro -instances $sram_inst -voltage_domains CORE \
  -grid_over_boundary
add_pdn_connect -grid sram -layers {Metal3 Metal4}
pdngen

set_placement_padding -global -left 1 -right 1
global_placement -density $::env(PLACEMENT_DENSITY) -skip_io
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
repair_antennas $diode -iterations 3 -ratio_margin 20 -allow_congestion
estimate_parasitics -global_routing
detailed_route -droute_end_iter $::env(DROUTE_END_ITER)
for { set i 0 } { $i < 3 && [check_antennas] } { incr i } {
  if { ![repair_antennas $diode -ratio_margin 20 -allow_congestion] } { break }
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
