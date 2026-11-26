# Writes the abstract LEF of a block from its final DEF.
read_lef $::env(TECH_LEF)
foreach lef [glob $::env(CELL_LEF_DIR)/*.lef] { read_lef $lef }
foreach lef $::env(EXTRA_LEFS) { read_lef $lef }
read_def $::env(DEF_FILE)
write_abstract_lef $::env(OUT_LEF)
