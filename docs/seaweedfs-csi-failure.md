# SeaweedFS: failed attempts and verdict

## Attempt 1: Official Nomad CSI node plugin
- Job: seaweedfs-csi-node.hcl (custom, based on official pattern)
- Result: deployment failed, unhealthy allocations; plugin never registered
- Error: nomad plugin status -> no plugins found; mount-service no logs, plugin never started
- Root cause (from official docs): official deployment requires 3+ nodes with static IPs
  and PostgreSQL filer backend; single-node Docker SeaweedFS deviates from prerequisites.

## Attempt 2: Native FUSE mount (`weed mount`) in privileged container
- Command: weed mount -filer=172.17.0.2:8888 -dir=/mnt/seaweed -dirAutoCreate
- Error: "failed to create directory /mnt/seaweed: mkdir /mnt/seaweed: permission denied"
  (image entrypoint drops to UID 1000 via su-exec; --user root does not change it)
- Retry with host bind mount + :rshared:
  "path /home/thanushabai/weed-mnt is mounted on / but it is not a shared mount"
- After `sudo mount --make-shared /`:
  "Target mount point is not available: /mnt/seaweed"
- Verdict: native FUSE mount not achievable in this WSL2 Docker environment.

## Attempt 3: SeaweedFS S3 gateway + s3fs
- Gateway started without config: anonymous requests -> AccessDenied
- With -iam.config and identities block: "Failed to load IAM configuration: no signing key found"
  (identities is not supported by -iam.config; correct flag for basic credentials is -s3.config)
- With -s3.config: s3fs mounted successfully (`s3fs on /mnt/s3 type fuse.s3fs`)
- BUT: fio wrote 79999-byte JSON with read bw 1149754 KB/s (~1122 MB/s),
  impossible for S3 over HTTP. `aws s3 ls s3://testvol/ --recursive` returned EMPTY.
  => fio wrote to local overlay cache, not S3.
- Verdict: s3fs mounted but fio did not write through to S3; result is INVALID.
  File kept as raw/fio-seaweedfs-s3fs-run1-INVALID-localdisk4.json

## Final verdict for SeaweedFS
SeaweedFS could not be benchmarked via CSI, native FUSE, or S3+s3fs in this
WSL2 single-node lab. This supports the hypothesis that S3-only storage behind
FUSE is not a reliable POSIX replacement. SeaweedFS is documented as
"not benchmarked in this environment"; baseline Docker volume numbers stand.

## Attempt 4: s3fs with cache disabled
- Added: stat_cache_expire=0, max_stat_cache_size=0, dir_cache_timeout=0
- Result: "fuse: unknown option `dir_cache_timeout=0`" (s3fs version too old; -o no_dir_cache required)
- Retry with -o no_dir_cache: mount failed again.
- Verdict: s3fs could not be forced to write through to SeaweedFS S3 in this environment.
  fio results over s3fs are invalid (local cache, not S3). SeaweedFS closed as unbenchmarkable.

## Attempt 5: s3fs with working credentials (final)
- Gateway: `chrislusf/seaweedfs` with `-e AWS_ACCESS_KEY_ID=[REDACTED-USER] -e AWS_SECRET_ACCESS_KEY=[REDACTED-PASS] -e S3_BUCKET=testvol`
- AWS CLI: `aws s3 ls` listed `testvol` (credentials work)
- s3fs mount: `s3fs on /mnt/s3 type fuse.s3fs` (mount succeeded)
- Write test: `echo hello > /mnt/s3/testfile.txt` FAILED with "Software caused connection abort"
- Verdict: s3fs can mount SeaweedFS S3 but cannot write through it.
  SeaweedFS S3 is not a reliable POSIX backend for s3fs in this lab.
