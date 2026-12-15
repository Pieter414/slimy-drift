"""Verify an APK and print the SHA-256 fingerprint of its one signing identity."""
import hashlib
import re
import ssl
import subprocess
import sys


def fingerprint(report):
    # Build Tools can label a signer by number or by Android API range.
    # Hash the DER instead of depending on a particular text label or locale.
    certificates = re.findall(
        rb"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", report, re.DOTALL
    )
    identities = {
        hashlib.sha256(ssl.PEM_cert_to_DER_cert(cert.decode("ascii"))).hexdigest()
        for cert in certificates
    }
    if len(identities) != 1:
        raise ValueError(f"Expected one Android signer, found {len(identities)}")
    return identities.pop()


def verify(signer, apk):
    report = subprocess.check_output([signer, "verify", "--print-certs", "--print-certs-pem", apk])
    return fingerprint(report)


if __name__ == "__main__":
    try:
        print(verify(*sys.argv[1:]))
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        sys.exit(f"Android signature verification failed. {exc}")
