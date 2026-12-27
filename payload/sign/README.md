# Test signing keys (public, not secrets)

The `author.key` / `author.pem` and `distributor.key` / `distributor.pem` files in this directory are
**public test signing keys**. They are used only to sign `.wgt` packages for Tizen 2.4 with the kit's
own `tools/sign-wgt.py`. They are not secrets and carry no security value: anyone can read them, and
they are committed on purpose, as Tizen Studio does with its own SDK test certificates. Do not reuse them
for anything that needs real trust, and do not treat a package signed with them as coming from a verified
publisher.
