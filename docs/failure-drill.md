# Failure drill: stop storage during a write

## Setup
- Storage: RustFS S3 (rustfs/rustfs:latest), bucket rustfs-test
- Client: aws-cli s3 cp, 50 MB file
- Test file: /tmp/drill-data.bin, 50 MiB from /dev/urandom
- Before checksum: 302a4050de63b68210707b7028bdace3a6e0015dcf4bb6e547a6b3759258c19d

## Timeline (UTC)
- 13:49:46 upload started
- 13:49:48 docker stop rustfs (storage killed mid-upload)
- upload failed: AWS_IO_SOCKET_CONNECTION_REFUSED, exit code 1
- 13:49:57 rustfs restarted, object checked
- HeadObject: 404 Key "drill-data.bin" does not exist

## Checksums
- before: 302a4050de63b68210707b7028bdace3a6e0015dcf4bb6e547a6b3759258c19d
- after: no object, cannot compute

## Verdict
DATA LOST. The 50 MB upload did not complete before the storage stopped.
The object does not exist after restart. No partial object, no corruption;
the upload was aborted and the key was never committed.

## Evidence files
- raw/drill-timeline.txt
- raw/drill-checksum-before.txt
- raw/drill-checksum-after.txt (missing file, recorded as No such file)

## What this shows
RustFS S3 does not commit an object until the upload completes. An interrupted
upload leaves no object. This is expected S3 behavior (atomic object creation),
and it means a client must retry. It is NOT data corruption; it is data loss
of the in-flight object only.
