# rkit-run.awk — root bridge runner. Sources /tmp/rkit-stage.sh (the staged step) and
# frames its output with RKIT_BEGIN / RKIT_END markers plus RKIT_RC=<rc>, which the
# installer parses to recover the stage's exit status over the sdb shell channel.
BEGIN {
  print "RKIT_BEGIN"
  rc=system("/bin/bash -c \". /tmp/rkit-stage.sh\"")
  print "RKIT_END"
  print "RKIT_RC=" rc
}
