# Compile TSMC 28nm HPC+ 4096x64 single-port SRAM .lib -> .db into /tmp/nutshell_v15_sram_db
set sram_lib_dir "/home/ray/pdk/TSMC28/sram/TSMCHOME/sram/Front_End/timing_power_noise/NLDM/tsn28hpcpl2spsrammacros_180a/TS1N28HPCPL2SVTB4096X64M4MWBASO"
set out_dir "/tmp/nutshell_v15_sram_db"
file mkdir $out_dir

set corners {
  ssg0p81v125c
  ssg0p81vm40c
  tt0p9v25c
  ffg0p99v0c
  ffg0p99v125c
}

foreach c $corners {
  set lib_file "${sram_lib_dir}/TS1N28HPCPL2SVTB4096X64M4MWBASO_${c}.lib"
  set db_file  "${out_dir}/TS1N28HPCPL2SVTB4096X64M4MWBASO_${c}.db"
  puts "=== Compiling ${c} -> ${db_file} ==="
  read_lib $lib_file
  write_lib "TS1N28HPCPL2SVTB4096X64M4MWBASO_${c}" -format db -output $db_file
  remove_design -all
}

exit
