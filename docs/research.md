# Research: storage options

Read date for all claims below: 2026-12-02.

## SeaweedFS

| Claim | Value | Source | Tag |
|---|---|---|---|
| Maintenance | Active; CSI driver repo indexed 2026-09 | https://github.com/seaweedfs/seaweedfs-csi-driver | verified |
| License | Apache 2.0 | https://github.com/seaweedfs/seaweedfs | verified |
| CSI driver | Yes, separate repo; Nomad deployment documented | https://github.com/seaweedfs/seaweedfs-csi-driver/blob/master/deploy/nomad/README.md | verified |
| Nomad prerequisites | 3+ nodes with static IPs, PostgreSQL for filer, both controller and node plugins | https://github.com/seaweedfs/seaweedfs-csi-driver/blob/master/deploy/nomad/README.md | verified |
| POSIX via FUSE | Native `weed mount` exists; s3fs path also tested | local lab + https://github.com/seaweedfs/seaweedfs | verified |
| Known limit | CSI needs multi-node cluster; single-node lab could not deploy it | local lab evidence | verified (local) |

## RustFS

| Claim | Value | Source | Tag |
|---|---|---|---|
| Maintenance | Active; `rustfs/rustfs:latest` pulled 2026-11-30 | local `docker pull` | verified (local) |
| License | Apache 2.0 (per repo) | https://github.com/rustfs/rustfs | verified |
| CSI driver | Not tested in this lab; only S3 API used | local lab | verified (local) |
| S3 compatibility | AWS CLI `s3 mb`/`s3 ls` worked against `rustfs-test` | local lab evidence | verified (local) |
| POSIX via FUSE | s3fs mounted but first write failed with `Software caused connection abort` | local lab evidence | verified (local) |
| Known limit | `RUSTFS_SECRET_KEY` must be >= 8 bytes (startup validation) | local lab evidence | verified (local) |

## MinIO (not tested)

| Claim | Value | Source | Tag |
|---|---|---|---|
| Status | Community edition in maintenance mode; no new features, users pushed to enterprise | https://github.com/minio/minio | verified |
| Why not tested | Maintenance mode; not a viable long-term self-hosted option | task scope | verified |

## Garage (not tested)

| Claim | Value | Source | Tag |
|---|---|---|---|
| License | AGPLv3 | https://github.com/deuxfleurs-org/garage | verified |
| Why not tested | AGPL license may introduce compliance questions for the migration plan | task scope | verified |

## Notes
- "verified" = official source or local raw evidence. "blog only" = secondary source not used for any claim here.
- All links were read on 2026-12-02.
