job "seaweedfs-csi-node" {
  type = "system"
  datacenters = ["dc1"]

  group "node" {
    task "mount-service" {
      driver = "docker"

      config {
        image = "chrislusf/seaweedfs-mount:dev"
        privileged = true
        network_mode = "host"
        args = [
          "--endpoint=unix:///var/lib/seaweedfs-mount/seaweedfs-mount.sock"
        ]
      }

      volume_mount {
        volume      = "seaweedfs_mount_socket"
        destination = "/var/lib/seaweedfs-mount"
      }

      volume_mount {
        volume      = "nomad_csi_seaweedfs"
        destination = "/csi-data"
      }
    }

    task "plugin" {
      driver = "docker"

      config {
        image = "chrislusf/seaweedfs-csi-driver:v1.3.9"
        privileged = true
        network_mode = "host"
        args = [
          "--endpoint=unix:///csi-sock/csi.sock",
          "--filer=172.17.0.2:8888",
          "--nodeid=${attr.unique.hostname}",
          "--mountEndpoint=unix:///var/lib/seaweedfs-mount/seaweedfs-mount.sock",
          "--components=node"
        ]
      }

      csi_plugin {
        id                  = "seaweedfs"
        type                = "node"
        mount_dir           = "/csi-sock"
        stage_publish_base_dir = "/csi-data/node/seaweedfs"
      }

      volume_mount {
        volume      = "seaweedfs_mount_socket"
        destination = "/var/lib/seaweedfs-mount"
      }

      volume_mount {
        volume      = "nomad_csi_seaweedfs"
        destination = "/csi-data"
      }
    }

    volume "seaweedfs_mount_socket" {
      type      = "host"
      source    = "seaweedfs_mount_socket"
      read_only = false
    }

    volume "nomad_csi_seaweedfs" {
      type      = "host"
      source    = "nomad_csi_seaweedfs"
      read_only = false
    }
  }
}
