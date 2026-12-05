# Frigate NVR

Built by `terraform/proxmox/frigate` and installed by `ansible/playbooks/deployment/app-frigate.yaml` (role `frigate`) on every host in `frigate_servers`. Every option and its default is in [the role's defaults](../../ansible/roles/frigate/defaults/main.yaml).

## What it does

- Records each camera's main stream as-is (no transcoding) when there is motion, and keeps recordings, alerts and detections for 7 days (`frigate_record_days`, `frigate_event_days`).
- Detects objects on each camera's sub stream with OpenVINO's bundled model on the CPU; no GPU or accelerator is needed for a few cameras.
- Pulls each stream once through go2rtc and restreams it, so viewers add no load on the cameras.
- Stores recordings on an NFS share (`frigate_nfs_source`). Docker waits for the mount at boot, so recordings never land on the OS disk. Put a quota on the share: Frigate's retention deletes old recordings, and the quota caps whatever happens.
- Serves the authenticated UI on 443 with an ACME certificate when `frigate_domain` is set. The unauthenticated API (5000) is published on loopback only.

The camera account comes from Vault: `FRIGATE_RTSP_USER` and `FRIGATE_RTSP_PASSWORD` at `frigate`. Use one read-only account on every camera. The first start prints an admin password in the container log (`docker logs frigate`); change it in the UI and keep it in Vault.

## Monitoring

Add the host to `monitoring_clients` with a local scrape target, so its metrics reach Prometheus without exposing port 5000, and alert from the monitoring host:

```yaml
frigate_servers:
  hosts:
    nvr:
      frigate_nfs_source: "nas.example.com:/mnt/pool/cameras"
      frigate_domain: nvr.example.com
      frigate_cameras:
        - { name: front, host: 192.0.2.3, main_path: Preview_01_main, sub_path: Preview_01_sub }
      monitoring_client_scrape_targets:
        - { name: frigate, address: "127.0.0.1:5000", metrics_path: /api/metrics }
```

`frigate_camera_fps` (per `camera_name`) at 0 means a camera stopped sending; the share's fullness is `node_filesystem_avail_bytes` for `frigate_media_dir`. See `monitoring_server_metric_alerts` in [monitoring](../monitoring.md).
