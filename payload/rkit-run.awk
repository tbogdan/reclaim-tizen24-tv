BEGIN {
  print "RKIT_BEGIN"
  rc=system("/bin/bash -c \". /tmp/rkit-stage.sh\"")
  print "RKIT_END"
  print "RKIT_RC=" rc
}
