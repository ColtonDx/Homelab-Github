# Kubernetes

Everything that runs on the Kubernetes clusters, applied by Flux. Apps are written once and shared by every cluster that runs them.

## Layout

```
kubernetes/
├── clusters/<cluster>/     # what one cluster runs; flux bootstrap points the cluster here
├── infrastructure/
│   ├── controllers/        # External Secrets, storage, ingress: base/ for every cluster, proxmox/ and azure/ for the rest
│   └── configs/            # things that need the controllers' CRDs, like the Vault secret store
└── apps/
    ├── base/<app>/         # one folder per app
    └── <cluster>/          # the list of apps that cluster runs, plus any patches
```

## Load order

Each cluster applies these Flux Kustomizations, each waiting for the one before:

1. **infra-controllers**: installs the controllers.
2. **infra-configs**: the `vault` ClusterSecretStore, which reaches Vault using the `cluster-bootstrap` Secret.
3. **apps**: deploys the cluster's apps, filling in `${VAR}` placeholders from the `cluster-settings` ConfigMap.
4. **monitoring** (alongside apps, also after infra-configs): Alloy, which pushes metrics to the monitoring server. Kept separate so it never holds up the apps.

## Variables

Apps write site details as placeholders, e.g. `host: it-tools.${CLUSTER_SUBDOMAIN}.${DOMAIN}`. Flux replaces them from the `cluster-settings` ConfigMap, which bootstrap-secrets.yaml writes from the inventory's `talos.cluster_vars`. Adding a key there (and re-running it) makes it available to every app. These are plain settings; secrets go through ExternalSecrets.

A literal `${...}` that must not be replaced is written `$${...}`.

## Ingress

On Proxmox clusters, MetalLB gives Traefik one LAN address (`INGRESS_IP` in `cluster-settings`), announced from one node at a time and moved if that node goes down. Traefik runs on every node and serves every app's Ingress, with a wildcard certificate for `*.${CLUSTER_SUBDOMAIN}.${DOMAIN}` from cert-manager (Let's Encrypt, Cloudflare DNS challenge; token from Vault at `kube/<cluster>/cert-manager`, field `CLOUDFLARE_API_TOKEN`). Point a wildcard DNS record for that subdomain at `INGRESS_IP`.

## Storage

On Proxmox clusters, Longhorn is the default StorageClass: each volume keeps a replica on three nodes, on the data disk Talos mounts at `/var/mnt/longhorn`. Its UI has no ingress; reach it with `kubectl -n longhorn-system port-forward svc/longhorn-frontend 8080:80`. Every volume is backed up each night to the S3 bucket `LONGHORN_BACKUP_BUCKET` at `S3_ENDPOINT` / `S3_REGION` (in `cluster-settings`), keeping 14; the S3 key comes from Vault at `kube/<cluster>/longhorn`, fields `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` (`infrastructure/configs/proxmox/longhorn`).

## Databases

CloudNativePG (`infrastructure/controllers/base/cloudnative-pg`) runs Postgres for apps that need it, with the Barman Cloud plugin for backups to S3. The operator watches every namespace; each app gets its own `Cluster` in its own namespace, never a shared one, so a failure, restore or upgrade touches one app only.

- Critical apps run 3 instances with synchronous replication; low-stakes apps run 1.
- On Proxmox clusters, database volumes use the `longhorn-db` StorageClass: one Longhorn replica on the pod's own node, since Postgres keeps its own copies on the other instances.
- Each database is backed up to S3 by the plugin (point-in-time restore) and also dumped nightly with `pg_dump`, so it can be restored into any plain Postgres without Kubernetes.
- Backups go to the bucket `CNPG_BACKUP_BUCKET` at `S3_ENDPOINT` / `S3_REGION` (in `cluster-settings`), under one prefix per app (`<app>/` for base backups and WAL, `dumps/<app>/` for the dumps, `files/<app>/` for an app's own files where it has any, e.g. Vaultwarden's attachments); the S3 key comes from Vault at `kube/<cluster>/cloudnative-postgres`, fields `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`. `apps/base/2fauth/database` is the pattern to copy.

## Monitoring

On Proxmox clusters, Alloy (`infrastructure/monitoring/proxmox`) scrapes every Longhorn manager (job `longhorn`), every CloudNativePG instance (job `cnpg`, labelled `namespace` and `cnpg_cluster`), each node's kubelet (jobs `cadvisor` and `kubelet`, labelled `node`: real CPU, memory and network use per container, pod and node) and kube-state-metrics (job `kube-state-metrics`: capacity, requests, limits, pod phase, restarts) and pushes the metrics, labelled `cluster=<name>`, to the monitoring server's gateway at `MONITORING_SERVER` (in `cluster-settings`). The push password comes from Vault at `kube/<cluster>/monitoring`, field `MONITORING_PUSH_PASSWORD`. The alert rules live with the monitoring server's other rules.

## Secrets

Apps read secrets through ExternalSecrets that name the ClusterSecretStore `vault` and a Vault path. Every cluster has a store with that name, so an app's ExternalSecrets are the same on every cluster.

## Adding an app

Apps are grouped by kind, one namespace per group: `apps/base/<group>/` holds the group's namespace and a folder per app, and its kustomization sets the namespace for all of them. `tools` is for stateless utilities with no persistent data.

1. Create `apps/base/<group>/<app>/` with its manifests or HelmRelease, without a namespace, using placeholders for anything site-specific.
2. Add the app's folder to the group's `kustomization.yaml`.
3. For a new group, add `../base/<group>` to `apps/<cluster>/kustomization.yaml` for each cluster that should run it.
4. Give a web app's Ingress the annotations `uptime-kuma/name` (unique across Kuma) and `uptime-kuma/group`, the Kubernetes counterpart of a compose app's `Kuma.Name` label. The Uptime Kuma sync does not read them yet; until it does, add the check to `kuma_manual_monitors`.

## Bootstrapping a cluster

For the Talos cluster, `ansible/playbooks/terraform/build-project.yaml -e tf_project=terraform/proxmox/talos` does all of this. It builds the VMs, then `ansible/playbooks/talos/init-cluster.yaml` configures and bootstraps Talos, then `bootstrap-secrets.yaml` runs these steps:

1. Shows the cluster's API address and CA, for OpenBao's side of the login: the cluster's entry in `kubernetes_clusters` of `terraform/openbao/access` (Kubernetes auth, a role for External Secrets and a read-only policy).
2. Creates the `cluster-bootstrap` Secret. It's the one Secret Flux can't get from Vault, because it says how to reach Vault.
3. Applies `clusters/<cluster>/flux-system/`, after which Flux manages everything, including itself.


To upgrade Flux, regenerate `flux-system/gotk-components.yaml` with a newer Flux CLI (`flux install --export`) and commit it.
