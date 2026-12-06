# Checks of the harness itself, run by test_check_compares_strings in test/test_unit.py (not a
# test_*.awk file: its checks are meant to fail)
BEGIN {
  split("01 1.0", fields, " ") # strnums, which awk compares as numbers
  check("a field 01 is not 1", fields[1], 1)
  check("a field 1.0 is not 1", fields[2], 1)
  done()
}
