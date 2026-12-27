#!/usr/bin/env python3
# sign-wgt.py - sign an unsigned Tizen .wgt package for Tizen 2.4 (Samsung TVs).
#
# Produces author-signature.xml + signature1.xml: W3C XML Signature with a SHA-256 digest per
# package file, a SignatureProperties object digested under c14n11, SignedInfo signed with
# RSA-SHA256, signing certificates embedded in KeyInfo.
#
# The canonical XML byte layout is adapted from the Apps2Samsung TV-Store signer
# (https://github.com/Apps2Samsung/TV-Store, GPL-3.0-or-later, tizen-app/service/signer.js),
# which was verified byte-for-byte against the Tizen .NET signer; the digest/signature
# algorithms are switched from SHA-512 to SHA-256, because the Tizen 2.4 WRT only accepts
# SHA-256 / SHA-1 (SHA-512 signatures fail with "install failed[118]").
#
# RSA signing is done in pure Python (PKCS#1 v1.5, SHA-256) - no external tools needed.
#
# Usage:
#   sign-wgt.py --wgt in.wgt --out out.wgt \
#       [--author-key KEY --author-cert PEM] [--dist-key KEY --dist-cert PEM]
# Defaults: <kit>/payload/sign/{author.key,author.pem,distributor.key,distributor.pem}
import argparse
import base64
import hashlib
import os
import re
import sys
import zipfile

DSIG = 'http://www.w3.org/2000/09/xmldsig#'
SHA256 = 'http://www.w3.org/2001/04/xmlenc#sha256'
EXC_C14N = 'http://www.w3.org/2001/10/xml-exc-c14n#'
C14N11 = 'http://www.w3.org/2006/12/xml-c14n11'
RSA_SHA256 = 'http://www.w3.org/2001/04/xmldsig-more#rsa-sha256'
SIG_FILES = ('author-signature.xml', 'signature1.xml')
DIGEST_INFO_SHA256 = bytes.fromhex('3031300d060960864801650304020105000420')


# ---------- minimal DER / PEM / RSA ----------
def _der_tlv(data, i):
    tag = data[i]; i += 1
    ln = data[i]; i += 1
    if ln & 0x80:
        n = ln & 0x7F
        ln = int.from_bytes(data[i:i + n], 'big'); i += n
    return tag, data[i:i + ln], i + ln


def _der_int(v):
    return int.from_bytes(v, 'big')


def _pem_blocks(text, label):
    return re.findall(r'-----BEGIN ' + label + r'-----(.*?)-----END ' + label + '-----', text, re.S)


def load_rsa_key(path):
    with open(path, 'r', encoding='utf-8') as fh:
        text = fh.read()
    blocks = _pem_blocks(text, 'RSA PRIVATE KEY')
    if blocks:
        der = base64.b64decode(''.join(blocks[0].split()))
    else:
        blocks = _pem_blocks(text, 'PRIVATE KEY')
        if not blocks:
            raise SystemExit('no private key in ' + path)
        outer = base64.b64decode(''.join(blocks[0].split()))
        _, seq, _ = _der_tlv(outer, 0)          # SEQUENCE
        _, _, j = _der_tlv(seq, 0)              # version INTEGER
        _, _, j = _der_tlv(seq, j)              # AlgorithmIdentifier
        tag, octets, _ = _der_tlv(seq, j)       # OCTET STRING -> PKCS#1
        if tag != 0x04:
            raise SystemExit('unsupported private key in ' + path)
        der = octets
    _, seq, _ = _der_tlv(der, 0)
    _, ver, j = _der_tlv(seq, 0)                # version
    _, n_b, j = _der_tlv(seq, j)                # modulus
    _, e_b, j = _der_tlv(seq, j)                # public exponent
    _, d_b, j = _der_tlv(seq, j)                # private exponent
    return _der_int(n_b), _der_int(d_b)


def rsa_sha256_sign(data, key):
    n, d = key
    k = (n.bit_length() + 7) // 8
    t = DIGEST_INFO_SHA256 + hashlib.sha256(data).digest()
    em = b'\x00\x01' + b'\xff' * (k - len(t) - 3) + b'\x00' + t
    s = pow(int.from_bytes(em, 'big'), d, n)
    return s.to_bytes(k, 'big')


def pem_certs(path):
    out = []
    with open(path, 'r', encoding='utf-8') as fh:
        text = fh.read()
    for b in _pem_blocks(text, 'CERTIFICATE'):
        out.append(''.join(b.split()))
    if not out:
        raise SystemExit('no certificate in ' + path)
    return out


# ---------- XML signature ----------
def sha256_b64(data):
    return base64.b64encode(hashlib.sha256(data).digest()).decode()


def wrap76(s):
    return '\n'.join(s[i:i + 76] for i in range(0, len(s), 76))


def prop_canonical(target_id, role):
    return ('<Object xmlns="' + DSIG + '" Id="prop"><SignatureProperties xmlns:dsp="http://www.w3.org/2009/xmldsig-properties">'
            + '<SignatureProperty Id="profile" Target="#' + target_id + '"><dsp:Profile URI="http://www.w3.org/ns/widgets-digsig#profile"></dsp:Profile></SignatureProperty>'
            + '<SignatureProperty Id="role" Target="#' + target_id + '"><dsp:Role URI="http://www.w3.org/ns/widgets-digsig#role-' + role + '"></dsp:Role></SignatureProperty>'
            + '<SignatureProperty Id="identifier" Target="#' + target_id + '"><dsp:Identifier></dsp:Identifier></SignatureProperty>'
            + '</SignatureProperties></Object>')


def prop_stored(target_id, role):
    return prop_canonical(target_id, role).replace(' xmlns="' + DSIG + '"', '', 1)


def reference(uri, digest_b64, with_transform):
    t = ('<Transforms><Transform Algorithm="' + C14N11 + '"></Transform></Transforms>') if with_transform else ''
    ts = ('<Transforms><Transform Algorithm="' + C14N11 + '" /></Transforms>') if with_transform else ''
    canon = ('<Reference URI="' + uri + '">' + t + '<DigestMethod Algorithm="' + SHA256 + '"></DigestMethod>'
             + '<DigestValue>' + digest_b64 + '</DigestValue></Reference>')
    stored = ('<Reference URI="' + uri + '">' + ts + '<DigestMethod Algorithm="' + SHA256 + '" />'
              + '<DigestValue>' + digest_b64 + '</DigestValue></Reference>')
    return canon, stored


def build_signature(which, refs, prop_digest_b64, key, cert_pem):
    sig_id = 'AuthorSignature' if which == 'author' else 'DistributorSignature'
    role = 'author' if which == 'author' else 'distributor'
    ref_objs = [reference(u, d, tr) for (u, d, tr) in refs]
    prop_ref = reference('#prop', prop_digest_b64, True)
    si_canon = ('<SignedInfo xmlns="' + DSIG + '">'
                + '<CanonicalizationMethod Algorithm="' + EXC_C14N + '"></CanonicalizationMethod>'
                + '<SignatureMethod Algorithm="' + RSA_SHA256 + '"></SignatureMethod>'
                + ''.join(r[0] for r in ref_objs) + prop_ref[0] + '</SignedInfo>')
    sig_val = base64.b64encode(rsa_sha256_sign(si_canon.encode('utf-8'), key)).decode()
    si_stored = ('<SignedInfo>'
                 + '<CanonicalizationMethod Algorithm="' + EXC_C14N + '" />'
                 + '<SignatureMethod Algorithm="' + RSA_SHA256 + '" />'
                 + ''.join(r[1] for r in ref_objs) + prop_ref[1] + '</SignedInfo>')
    x509 = ''.join('<X509Certificate>\n' + wrap76(c) + '\n</X509Certificate>' for c in cert_pem)
    xml = ('<Signature Id="' + sig_id + '" xmlns="' + DSIG + '">' + si_stored
           + '<SignatureValue>' + sig_val + '</SignatureValue>'
           + '<KeyInfo><X509Data>' + x509 + '</X509Data></KeyInfo>'
           + prop_stored(sig_id, role) + '</Signature>')
    return xml.encode('utf-8')


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    sign_dir = os.path.join(os.path.dirname(here), 'payload', 'sign')
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument('--wgt', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--author-key', default=os.path.join(sign_dir, 'author.key'))
    ap.add_argument('--author-cert', default=os.path.join(sign_dir, 'author.pem'))
    ap.add_argument('--dist-key', default=os.path.join(sign_dir, 'distributor.key'))
    ap.add_argument('--dist-cert', default=os.path.join(sign_dir, 'distributor.pem'))
    a = ap.parse_args()

    author_key = load_rsa_key(a.author_key)
    dist_key = load_rsa_key(a.dist_key)
    author_certs = pem_certs(a.author_cert)
    dist_certs = pem_certs(a.dist_cert)

    zin = zipfile.ZipFile(a.wgt)
    entries = [i for i in zin.infolist() if not i.is_dir() and i.filename not in SIG_FILES]
    files = []
    for e in entries:
        files.append((e.filename, sha256_b64(zin.read(e.filename)), False))

    author_refs = [(name, dig, False) for (name, dig, _) in files]
    author_prop = sha256_b64(prop_canonical('AuthorSignature', 'author').encode('utf-8'))
    author_xml = build_signature('author', author_refs, author_prop, author_key, author_certs)

    dist_refs = [('author-signature.xml', sha256_b64(author_xml), False)] + author_refs
    dist_prop = sha256_b64(prop_canonical('DistributorSignature', 'distributor').encode('utf-8'))
    dist_xml = build_signature('distributor', dist_refs, dist_prop, dist_key, dist_certs)

    out = a.out
    if os.path.exists(out):
        os.remove(out)
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as zout:
        zi = zipfile.ZipInfo('author-signature.xml')
        zi.external_attr = 0o644 << 16
        zout.writestr(zi, author_xml)
        zi = zipfile.ZipInfo('signature1.xml')
        zi.external_attr = 0o644 << 16
        zout.writestr(zi, dist_xml)
        for e in entries:
            data = zin.read(e.filename)
            ni = zipfile.ZipInfo(e.filename, date_time=e.date_time)
            ni.external_attr = e.external_attr
            ni.compress_type = zipfile.ZIP_DEFLATED
            zout.writestr(ni, data)
    zin.close()
    print('signed: %s (%d files)' % (out, len(entries)))


if __name__ == '__main__':
    main()
