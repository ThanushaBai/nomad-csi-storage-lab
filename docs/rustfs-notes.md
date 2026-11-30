# RustFS lab notes

## Startup (working)
- Image: rustfs/rustfs:latest
- Container: rustfs, ports 9000 (S3), 9001 (console)
- Env: RUSTFS_ACCESS_KEY=rustfsadmin, RUSTFS_SECRET_KEY=rustfsadmin
- Health: {"service":"rustfs-endpoint","status":"ok"}
- Bucket: rustfs-test created via `aws-cli s3 mb`, region us-east-1
- Bucket list: 2026-11-30 15:04:06 rustfs-test

## Failed attempt
- RUSTFS_SECRET_KEY=secret -> "[FATAL] Command parse failed: error: RUSTFS_SECRET_KEY must be at least 8 bytes"
- Fixed with 12-character default pair.

## s3fs attempts
1. Mount succeeded: `s3fs on /mnt/s3 type fuse.s3fs`
   Write failed: `Software caused connection abort`
2. Retry with `-o nocopyapi -o norenameapi`: same write failure.
3. AWS CLI against the same bucket works. Failure is in s3fs, not RustFS.

## Verdict
RustFS S3 is healthy. s3fs cannot write through it in this lab.
Same failure mode as SeaweedFS. Confirms S3-behind-FUSE is not POSIX
for this workload. RustFS not benchmarked via the shared fio job file.
