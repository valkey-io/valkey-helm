# valkey-operator

![Version: 1.0.0-rc1](https://img.shields.io/badge/Version-1.0.0--rc1-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: v1.0.0-rc1](https://img.shields.io/badge/AppVersion-v1.0.0--rc1-informational?style=flat-square)

A Helm chart for deploying the [Valkey Operator](https://github.com/valkey-io/valkey-operator) on Kubernetes.

> **Note:** This chart is under active development. Some features are not yet available and are marked as TODOs in `values.yaml`.

> **Note:** This chart deploys the Valkey Operator, which manages ValkeyCluster resources. It is separate from the [valkey](../valkey/) chart, which deploys Valkey instances directly. You can use them independently

## Prerequisites

- Kubernetes 1.31+
- Helm 3.5+

## Upgrading

The chart renders the CRDs from its templates, so `helm upgrade` upgrades them with the operator. Chart 0.10.1 and earlier installed them from `crds/`, which Helm never upgrades; a release installed from one of those charts needs a one-off step before its first upgrade. See [UPGRADE.md](UPGRADE.md) for version-specific instructions.

The CRDs carry `helm.sh/resource-policy: keep` by default, so `helm uninstall` leaves them and every ValkeyCluster in place. The kept CRDs still carry this release's `meta.helm.sh/release-name` and `meta.helm.sh/release-namespace` annotations. To install the chart again under a different release name or namespace, pass `--take-ownership` to that `helm install` (Helm 3.17 or later), or rerun the `kubectl annotate` command in [UPGRADE.md](UPGRADE.md) with the new values first. Otherwise the install fails with `invalid ownership metadata`.

Because the CRDs are templates, `helm install --skip-crds` no longer leaves them out. To manage the CRDs outside the chart, set `crds.enabled: false`.

Argo CD 2.7 and later treats `helm.sh/resource-policy: keep` like `Delete=false`, so the CRDs survive deleting the Application. It still prunes them if they drop out of the rendered manifests, for example after setting `crds.enabled: false`. The ValkeyCluster CRD is also too large for Argo CD's client-side apply. Set both sync options on the CRDs:

```yaml
crds:
  annotations:
    argocd.argoproj.io/sync-options: ServerSideApply=true,Prune=false
```

## Installation

```bash
helm install valkey-operator valkey/valkey-operator \
  -n valkey-operator-system --create-namespace
```

Release candidates are prerelease chart versions, which Helm skips by default. Install one with `--version`, for example `--version 1.0.0-rc1`, or with `--devel`.

This will deploy the operator into the `valkey-operator-system` namespace. By default the operator watches for `ValkeyCluster` resources across all namespaces. Set `manager.watchNamespaces` to restrict it to specific namespaces, and `rbac.namespaced` to restrict its permissions to the same namespaces (see [Namespace-scoped RBAC](#namespace-scoped-rbac)).

## Creating a ValkeyCluster

Once the operator is running, create a ValkeyCluster:

```yaml
apiVersion: valkey.io/v1beta1
kind: ValkeyCluster
metadata:
  name: my-cluster
spec:
  shards: 3
  replicasPerShard: 1
```

## Configuration

See [values.yaml](values.yaml) for the full list of configurable parameters.

### Key parameters

| Parameter | Description | Default |
|---|---|---|
| `image.repository` | Operator image repository | `valkey-io/valkey-operator` |
| `image.tag` | Operator image tag | `""` (uses `.Chart.AppVersion`) |
| `replicaCount` | Number of operator replicas | `1` |
| `serviceAccount.create` | Create a ServiceAccount | `true` |
| `serviceAccount.automount` | Automount the ServiceAccount token. When `false`, the pod also sets `automountServiceAccountToken: false`; mount the token with `extraVolumes` and `extraVolumeMounts` | `true` |
| `extraVolumes` | Additional volumes for the operator pod | `[]` |
| `extraVolumeMounts` | Additional volume mounts for the manager container | `[]` |
| `crds.enabled` | Install and upgrade the ValkeyCluster and ValkeyNode CRDs with the chart | `true` |
| `crds.keep` | Add `helm.sh/resource-policy: keep` to the CRDs | `true` |
| `crds.annotations` | Extra annotations for the CRDs | `{}` |
| `rbac.create` | Create the operator manager ClusterRole and its binding (a ClusterRoleBinding, or RoleBindings with `rbac.namespaced`) and the aggregated admin/editor/viewer ClusterRoles | `true` |
| `rbac.aggregateClusterRoles` | Aggregate the admin/editor/viewer ClusterRoles into the built-in `admin`, `edit` and `view` ClusterRoles. When `false`, the three ClusterRoles are created without the aggregation labels | `true` |
| `rbac.namespaced` | Bind the manager ClusterRole with a RoleBinding in each namespace in `manager.watchNamespaces` instead of a ClusterRoleBinding. Requires a non-empty `manager.watchNamespaces` | `false` |
| `manager.leaderElection.enabled` | Enable leader election | `true` |
| `manager.watchNamespaces` | Restrict cache to these namespaces (cluster-wide if empty) | `[]` |
| `manager.defaultImages.valkey` | Valkey image for a ValkeyCluster that does not set `spec.image` (passes `--default-valkey-image`). Changing it rolls those clusters | `valkey/valkey:9.0.0` |
| `manager.defaultImages.exporter` | Exporter image for a ValkeyCluster that does not set `spec.exporter.image` (passes `--default-exporter-image`). Changing it rolls those clusters | `oliver006/redis_exporter:v1.88.0` |
| `podDisruptionBudget.enabled` | Enable PodDisruptionBudget | `false` |
| `podDisruptionBudget.minAvailable` | Minimum pods available during disruptions | `null` |
| `podDisruptionBudget.maxUnavailable` | Maximum pods unavailable during disruptions | `1` |
| `podDisruptionBudget.unhealthyPodEvictionPolicy` | Policy for evicting unhealthy pods | `""` |
| `topologySpreadConstraints` | Topology spread constraints for the operator pods | `[]` |
| `priorityClassName` | PriorityClass to assign to the operator pods | `""` |
| `metrics.enabled` | Enable the metrics endpoint | `true` |
| `metrics.port` | Metrics endpoint port | `8443` |
| `metrics.secure` | Serve metrics over HTTPS with authn/authz (passes `--metrics-secure=true`); renders the metrics RBAC. Requires `rbac.create` and `metrics.enabled` | `false` |
| `metrics.reader.binding.create` | Bind a scraper ServiceAccount to the `metrics-reader` ClusterRole. Requires `rbac.create`, `metrics.enabled`, and `metrics.secure` | `false` |
| `metrics.reader.binding.serviceAccountName` | Name of the scraper ServiceAccount to authorize. Supports templating; required when `binding.create` is `true` | `""` |
| `metrics.reader.binding.namespace` | Namespace of the scraper ServiceAccount. Supports templating; defaults to the release namespace when empty | `""` |
| `metrics.serviceMonitor.enabled` | Create a Prometheus ServiceMonitor for the metrics endpoint (requires the Prometheus Operator CRDs) | `false` |
| `metrics.serviceMonitor.namespace` | Namespace for the ServiceMonitor | `""` (release namespace) |
| `metrics.serviceMonitor.labels` | Additional labels for the ServiceMonitor | `{}` |
| `metrics.serviceMonitor.annotations` | Annotations for the ServiceMonitor | `{}` |
| `metrics.serviceMonitor.interval` | Scrape interval | `""` |
| `metrics.serviceMonitor.scrapeTimeout` | Scrape timeout | `""` |
| `metrics.serviceMonitor.scheme` | HTTP scheme used for scraping | `""` |
| `metrics.serviceMonitor.tlsConfig` | TLS configuration used when scraping | `{}` |
| `metrics.serviceMonitor.honorLabels` | Keep labels from the scraped target on collision | `false` |
| `metrics.serviceMonitor.relabelings` | relabelings applied before scraping | `[]` |
| `metrics.serviceMonitor.metricRelabelings` | metricRelabelings applied before ingestion | `[]` |
| `networkPolicy.enabled` | Enable creation of a NetworkPolicy for the operator pod | `false` |
| `resources.limits.cpu` | CPU limit | `500m` |
| `resources.limits.memory` | Memory limit | `128Mi` |
| `resources.requests.cpu` | CPU request | `10m` |
| `resources.requests.memory` | Memory request | `64Mi` |

### Mounting the ServiceAccount token explicitly

Some clusters require `automountServiceAccountToken: false` on every pod and reject pods that rely on the automatic token mount. The operator still needs a token to reach the Kubernetes API, so turn the automount off and mount a projected token yourself. This is the same volume Kubernetes adds when it automounts:

```yaml
serviceAccount:
  automount: false

extraVolumes:
  - name: kube-api-access
    projected:
      defaultMode: 0444
      sources:
        - serviceAccountToken:
            path: token
            expirationSeconds: 3607
        - configMap:
            name: kube-root-ca.crt
            items:
              - key: ca.crt
                path: ca.crt
        - downwardAPI:
            items:
              - path: namespace
                fieldRef:
                  fieldPath: metadata.namespace

extraVolumeMounts:
  - name: kube-api-access
    mountPath: /var/run/secrets/kubernetes.io/serviceaccount
    readOnly: true
```

With `serviceAccount.automount: false` and no such volume, the operator has no credentials and does not start.

### Network policy

In clusters that default-deny traffic, you can attach a NetworkPolicy to the operator pod by setting `networkPolicy.enabled: true`. It is disabled by default, so the default behavior is unchanged. This naming mirrors the [valkey chart](../valkey) (`enabled`, `extraIngress`, `extraEgress`) for a consistent experience across both charts.

Once enabled, the chart automatically adds the egress the operator needs to function — DNS, the Kubernetes API server, and the managed Valkey pods on the Valkey port (`6379`) — so locking down egress doesn't break reconciliation. The Valkey egress rule targets the namespaces in `manager.watchNamespaces`; when that list is empty (watch all namespaces) it allows the Valkey port to every namespace. The `policyTypes` field is derived automatically from the rules in effect, and optional `labels` and `annotations` are added to the resource.

You can tune or disable this behavior:

| Field | Default | Description |
| --- | --- | --- |
| `networkPolicy.enabled` | `false` | Enable creation of a NetworkPolicy for the operator pod. |
| `networkPolicy.defaultEgressRules` | `true` | Inject the operator's required egress. Set `false` to manage all egress yourself. |
| `networkPolicy.valkeyPort` | `6379` | Port the operator uses to reach Valkey pods. |
| `networkPolicy.apiServerPort` | `6443` | Kubernetes API server port. |
| `networkPolicy.dnsNamespace` | `kube-system` | Namespace running kube-dns / CoreDNS. |
| `networkPolicy.extraIngress` | `[]` | Additional ingress rules appended verbatim to the policy (templated with `tpl`). |
| `networkPolicy.extraEgress` | `[]` | Additional egress rules merged with the default operator egress (templated with `tpl`). |
| `networkPolicy.labels` | `{}` | Extra labels to add to the NetworkPolicy. |
| `networkPolicy.annotations` | `{}` | Extra annotations to add to the NetworkPolicy. |

The operator pod exposes the metrics port (`8443` when `metrics.enabled`) and a health probe port (`8081`). The example below allows Prometheus to scrape metrics from a `monitoring` namespace; the operator egress rules are added for you:

```yaml
networkPolicy:
  enabled: true
  labels: {}
  annotations: {}
  extraIngress:
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: monitoring
      ports:
        - protocol: TCP
          port: 8443
  # Any extra egress here is merged with the default operator egress rules.
  extraEgress: []
```

### Namespace-scoped RBAC

`manager.watchNamespaces` limits which namespaces the operator watches. Kubernetes authorizes the operator ServiceAccount through RBAC, so with the default manager ClusterRoleBinding the ServiceAccount keeps its permissions in every namespace. Set `rbac.namespaced: true` to grant them only in the watched namespaces:

```yaml
rbac:
  namespaced: true
manager:
  watchNamespaces:
    - team-a
    - team-b
```

With this setting the chart:

- keeps the manager ClusterRole, which grants nothing on its own;
- renders a `*-manager` RoleBinding in each namespace in `manager.watchNamespaces` that binds that ClusterRole to the operator ServiceAccount in the release namespace, so the permissions apply only in that namespace;
- omits the manager ClusterRoleBinding;
- keeps the leader-election Role and RoleBinding in the release namespace.

Rendering fails when `manager.watchNamespaces` is empty or an entry renders as an empty name. Each watched namespace must exist before you install or upgrade the release. When you switch an existing release to `rbac.namespaced: true`, `helm upgrade` removes the release's manager ClusterRoleBinding. The aggregated ClusterRoles below and the metrics RBAC keep their current behavior.

### Multiple operator installations

Several releases of the chart can share a cluster when each watches its own namespaces, set with `manager.watchNamespaces` and `rbac.namespaced`. The CRDs are cluster-scoped, so only one release can install them. Every other release sets `crds.enabled: false`, or its install fails with `invalid ownership metadata`:

```yaml
crds:
  enabled: false
manager:
  watchNamespaces:
    - team-b
rbac:
  namespaced: true
```

Every operator runs against the CRDs that one release installs, so that release should run the newest chart version. Upgrade it first.

### Aggregated ClusterRoles

When `rbac.create` is enabled (the default), the chart also ships three aggregated
ClusterRoles for the `valkeyclusters` and `valkeynodes` custom resources, following the
[kubebuilder convention](https://kubernetes.io/docs/reference/access-authn-authz/rbac/#aggregated-clusterroles):

| Role | Aggregation label | Access |
|---|---|---|
| `*-valkey-admin` | `rbac.authorization.k8s.io/aggregate-to-admin` | Full management of the CRs (read-only on status) |
| `*-valkey-editor` | `rbac.authorization.k8s.io/aggregate-to-edit` | Create/update/delete the CRs (read-only on status) |
| `*-valkey-viewer` | `rbac.authorization.k8s.io/aggregate-to-view` | Read-only access to the CRs and status |

These roll up into the built-in `admin`, `edit`, and `view` ClusterRoles, so cluster
admins can grant tenants access to the Valkey CRDs without handing out the operator's own
controller permissions.

Aggregation gives that access to every subject that holds `admin`, `edit` or `view` in a
namespace. To choose who gets it, set `rbac.aggregateClusterRoles: false`. The chart then
creates the three ClusterRoles without the aggregation labels, and you bind them to the
subjects that should manage or read the Valkey custom resources:

```bash
kubectl create rolebinding valkey-editor -n team-a \
  --clusterrole=<fullname>-valkey-editor --group=team-a-developers
```

When you set it to `false` on an existing release, `helm upgrade` removes the labels, and
Kubernetes removes the Valkey rules from the built-in ClusterRoles.

## Metrics and RBAC

By default the operator serves its controller-runtime metrics over plain HTTP. Set
`metrics.secure: true` to serve them over HTTPS with authentication and authorization,
following the [kubebuilder secure-metrics convention](https://book.kubebuilder.io/reference/metrics.html).
When secure serving is enabled (and `rbac.create` is `true`), the chart renders:

- a `*-metrics-auth` ClusterRole + ClusterRoleBinding granting the operator ServiceAccount
  `create` on `tokenreviews.authentication.k8s.io` and `subjectaccessreviews.authorization.k8s.io`,
  so it can authenticate and authorize incoming scrape requests; and
- a `*-metrics-reader` ClusterRole granting `get` on the `/metrics` non-resource URL.

A scraper must present a token whose ServiceAccount is bound to `metrics-reader`. You can
bind it yourself, or let the chart do it by opting in:

```yaml
metrics:
  secure: true
  reader:
    binding:
      create: true
      # Supports templating, e.g. "{{ .Release.Name }}-prometheus"
      serviceAccountName: prometheus
      # Defaults to the release namespace when empty
      namespace: monitoring
```

`serviceAccountName` is required when `binding.create` is `true`; rendering fails otherwise.
Both `metrics.secure` and `metrics.reader.binding.create` default to `false`, so existing
installs keep serving metrics over insecure HTTP unless you opt in.

## Source Code

* <https://github.com/valkey-io/valkey-operator>
