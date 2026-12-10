# -------------------------------
# BUG: onetrue awk (awk version 20231127, Ubuntu 24.04 package original-awk)
# split() with a separator of one character also splits at the newlines (expected: 2 parts);
# with the separator as a regex, it does not
# -------------------------------
# command > original-awk -f onetrue_awk_bug_20261211.awk
# stdout  > 3 2
# -------------------------------
BEGIN {
  s = "a\nb;c"
  print split(s, p, ";"), split(s, q, /;/)
}
# -------------------------------
