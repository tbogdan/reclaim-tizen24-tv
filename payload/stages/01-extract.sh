export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
rm -rf /tmp/kit-payload; mkdir -p /tmp/kit-payload
tar xzf /tmp/kit-payload.tgz -C /tmp/kit-payload; rc=$?
ls /tmp/kit-payload
exit $rc
