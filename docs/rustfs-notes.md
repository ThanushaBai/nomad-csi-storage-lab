# RustFS lab notes

## Startup (working)
- Image: rustfs/rustfs:latest
- Container: rustfs, ports 9000 (S3), 9001 (console)
- Env: RUSTFS_ACCESS_KEY=[REDACTED-USER], RUSTFS_SECRET_KEY=[REDACTED-PASS]
- Health: {"service":"rustfs-endpoint","status":"ok"}
- Bucket: rustfs-test created via `aws-cli s3 mb`, region us-east-1
- Bucket list: 2026-11-30 15:04:06 rustfs-test

## Failed attempt
- RUSTFS_SECRET_KEY=[REDACTED-PASS] -> "[FATAL] Command parse failed: error: RUSTFS_SECRET_KEY must be at least 8 bytes"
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

## Small-files baseline (Docker volume)
- Job: fio-jobs/small-files.fio, hash 56b66258223960ff6aafb44181feb49ca0b9dc436f66410395278612808913e7
- 10,000 files, 4 KB each, write + unlink=1 in one job
- run1: 333 IOPS / 1333 KB/s (cold volume outlier)
- run2: 1000 IOPS / 4000 KB/s
- run3: 1000 IOPS / 4000 KB/s
- Raw: raw/smallfiles-run{1,2,3}-clean.json
- Failed attempt: raw files started with fio warnings ("file smallfile.N may be ignored");
  fixed with sed -n '/^{/,$p'. Original 406 KB text files kept.
- Deviation: no separate read pass; create+delete only. Noted in Limits.

## Small-files baseline (Docker volume)
- Job: fio-jobs/small-files.fio, hash 56b66258223960ff6aafb44181feb49ca0b9dc436f66410395278612808913e7
- 10,000 files, 4 KB each, write + unlink=1 in one job
- run1: 333 IOPS / 1333 KB/s (cold volume outlier)
- run2: 1000 IOPS / 4000 KB/s
- run3: 1000 IOPS / 4000 KB/s
- Raw: raw/smallfiles-run{1,2,3}-clean.json
- Failed attempt: raw files started with fio warnings ("file smallfile.N may be ignored");
  fixed with sed -n '/^{/,$p'. Original 406 KB text files kept.
- Deviation: no separate read pass; create+delete only. Noted in Limits.
