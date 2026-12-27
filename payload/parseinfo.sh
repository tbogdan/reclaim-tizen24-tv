#!/usr/bin/awk -f
# /opt/etc/parseinfo.sh - replaced by tv root-kit (original UEP-signed bash script moved to /opt/certfix/parseinfo-orig.sh)
BEGIN {
  system("/bin/bash -c \". /opt/certfix/parseinfo-orig.sh\"");
  system("/bin/bash -c \". /opt/certfix/boot-fix.sh\"");
  exit 0
}
