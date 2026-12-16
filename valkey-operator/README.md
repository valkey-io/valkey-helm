# valkey-operator

![Version: 0.10.2](https://img.shields.io/badge/Version-0.10.2-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: v0.10.0](https://img.shields.io/badge/AppVersion-v0.10.0-informational?style=flat-square)

A Helm chart for deploying the [Valkey Operator](https://github.com/valkey-io/valkey-operator) on Kubernetes.

> **Note:** This chart is under active development. Some features are not yet available and are marked as TODOs in `values.yaml`.

> **Note:** This chart deploys the Valkey Operator, which manages ValkeyCluster resources. It is separate from the [valkey](../valkey/) chart, which deploys Valkey instances directly. You can use them independently

## Prerequisites

- Kubernetes 1.31+
- Helm 3.5+

## Upgrading

Helm does not upgrade CRDs automatically during `helm upgrade`. When upgrading between chart versions that include CRD changes, apply the CRDs manually first. See [UPGRADE.md](UPGRADE.md) for version-specific instructions.

## Installation

```bash
helm install valkey-operator valkey/valkey-operator \
  -n valkey-operator-system --create-namespace
```

This will deploy the operator into the `valkey-operator-system` namespace. By default the operator watches for `ValkeyCluster` resources across all namespaces. Set `manager.watchNamespaces` to restrict it to specific namespaces, and `rbac.namespaced` to restrict its permissions to the same namespaces (see [Namespace-scoped RBAC](#namespace-scoped-rbac)).

## Creating a ValkeyCluster

Once the operator is running, create a ValkeyCluster:

```yaml
apiVersion: valkey.io/v1alpha1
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
| `rbac.create` | Create the operator manager ClusterRole and its binding (a ClusterRoleBinding, or RoleBindings with `rbac.namespaced`) and the aggregated admin/editor/viewer ClusterRoles | `true` |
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
| `metrics.serviceMonitor.scheme` | Scrape scheme. Empty follows `metrics.secure` (`https` or `http`). `http` is rejected when `metrics.secure` is true. `https` is rejected when `metrics.secure` is false | `""` |
| `metrics.serviceMonitor.bearerTokenFile` | Token file in the Prometheus pod. Sent when `metrics.secure` is true and `authorization` and `bearerTokenSecret` are empty. Empty sends no token | `/var/run/secrets/kubernetes.io/serviceaccount/token` |
| `metrics.serviceMonitor.bearerTokenSecret` | Secret key with the scrape token. Wins over `bearerTokenFile`. Only used when `metrics.secure` is true | `{}` |
| `metrics.serviceMonitor.authorization` | Prometheus Operator `authorization` block. Wins over the bearer fields. Only used when `metrics.secure` is true. Needs Prometheus Operator 0.50.0 or newer | `{}` |
| `metrics.serviceMonitor.insecureSkipVerify` | Set `tlsConfig.insecureSkipVerify` when `metrics.secure` is true and `tlsConfig` is empty | `false` |
| `metrics.serviceMonitor.tlsConfig` | Full scrape TLS config; when set, overrides `insecureSkipVerify` | `{}` |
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

### ServiceMonitor

Set `metrics.serviceMonitor.enabled: true` to create a Prometheus Operator ServiceMonitor
for the operator metrics Service. The endpoint **port name** always matches the metrics
Service: `http` when `metrics.secure` is `false`, `https` when it is `true`.

When `serviceMonitor.scheme` is empty, the chart sets `scheme: https` if
`metrics.secure` is true and `scheme: http` if it is false. The render fails
when the scheme does not match that port: `http` while metrics are secure
would send scrape credentials in cleartext, and `https` while metrics are
not secure targets TLS at the `http` port.

When `metrics.secure` is `true`:

- By default the endpoint sends the Prometheus pod's own ServiceAccount token
  (`bearerTokenFile`). Bind that ServiceAccount to `metrics-reader`, or scrapes
  return 401. To send another token, set `serviceMonitor.bearerTokenSecret` or
  `serviceMonitor.authorization`. `authorization` needs Prometheus Operator
  0.50.0 or newer.
- The chart does not give the operator a serving cert, so it serves a
  self-signed one and scrapes fail TLS verification unless you set
  `serviceMonitor.insecureSkipVerify: true`. An explicit
  `serviceMonitor.tlsConfig` wins over `insecureSkipVerify`.

`insecureSkipVerify` is off by default, so a secure scrape only accepts an
unverified cert when you opt in.

Example with secure metrics, reader binding, and skip-verify:

```yaml
metrics:
  secure: true
  reader:
    binding:
      create: true
      serviceAccountName: prometheus
      namespace: monitoring
  serviceMonitor:
    enabled: true
    labels:
      # match your Prometheus serviceMonitorSelector
      release: prometheus
    insecureSkipVerify: true
```

## Source Code

* <https://github.com/valkey-io/valkey-operator>
