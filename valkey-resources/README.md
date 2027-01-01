# valkey-resources

![Version: 0.7.0](https://img.shields.io/badge/Version-0.7.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: v0.10.0](https://img.shields.io/badge/AppVersion-v0.10.0-informational?style=flat-square)

Deploys a single operator managed `ValkeyCluster`. Does not install the operator.

## Prerequisites

* Kubernetes 1.31+
* Helm 3.5+
* [valkey-operator](../valkey-operator/) **v0.10.0+** installed (CRDs present)

Without matching CRDs the API server rejects `ValkeyCluster` on apply. Helm does not upgrade CRDs for you; apply the operator chart CRDs when moving to v0.10.0. See [CHANGELOG.md](CHANGELOG.md) and the operator [v0.10.0](https://github.com/valkey-io/valkey-operator/releases/tag/v0.10.0) notes.

## Install

```bash
helm install valkey-operator valkey/valkey-operator \
  -n valkey-operator-system --create-namespace

helm install my-cluster valkey/valkey-resources -n valkey
```

### Examples

Copy-paste values for common shapes live under [`examples/`](examples/) (operator v0.6.0+). Start with `minimal.yaml` and `scheduling-node-spread.yaml` for production node HA via `scheduling.node.spread`. See [`examples/README.md`](examples/README.md).

```bash
helm install my-cluster ./valkey-resources -n valkey \
  -f valkey-resources/examples/scheduling-node-spread.yaml
```

Further examples and helm unittest render smoke for that directory are planned as a follow-up.

## Configuration

`cluster.spec` holds `ValkeyCluster.spec`. It is validated by `values.schema.json`, which follows the ValkeyCluster CRD at the chart's `appVersion`, so a misspelled or unknown key fails the render with a schema error. Kubernetes types embedded in the spec (`resources`, `affinity`, `tolerations`, `topologySpreadConstraints`, `containers`, `config` and similar) stay open and accept any content. Every field also accepts `null`. `cluster` accepts only `annotations`, `labels`, `image`, `exporter`, `spec`, `additionalSpec` and `additionalSpecString`. Nested under `cluster` so future CR kinds can sit beside it without a generic top-level `spec`. [values.yaml](values.yaml) documents every field as commented-out YAML.

String values in `cluster.spec`, `cluster.labels`, and `cluster.annotations` are run through Helm `tpl`, so you can reference release metadata or `extraValues`. Validation runs before `tpl`, so a templated string on a field typed as integer, boolean or enum is rejected: use `cluster.additionalSpecString` for those (see below).

```yaml
extraValues:
  tlsSecret: my-shared-tls

cluster:
  spec:
    shards: 3
    replicasPerShard: 1
    networking:
      tls:
        certificates:
          server:
            secretName: "{{ .Values.extraValues.tlsSecret }}"
```

### `cluster.spec` scheduling and PDB shape (since operator v0.4.0)

Placement and PDB fields changed in the CRD. Use the nested forms in values:

```yaml
cluster:
  spec:
    shards: 3
    replicasPerShard: 1
    podDisruptionBudget:
      mode: Cluster   # or Disabled
    scheduling:
      priorityClassName: high-priority
      node:
        spread:
          shard:
            mode: Required    # same-shard pods not co-located (anti-affinity)
          primaries:
            mode: Preferred
          pods:
            mode: Disabled
```

See [values.yaml](values.yaml), [CHANGELOG.md](CHANGELOG.md), and the [ValkeyCluster API](https://github.com/valkey-io/valkey-operator/blob/main/docs/valkeycluster.md).

### `cluster.additionalSpec` and `cluster.additionalSpecString`

A ValkeyCluster field that is newer than the chart's `appVersion` is rejected in `cluster.spec`. Set it in `cluster.additionalSpec`, which is not validated:

```yaml
cluster:
  spec:
    shards: 3
  additionalSpec:
    someNewField: value
```

`cluster.additionalSpec` is deep-merged over `cluster.spec`, then `cluster.additionalSpecString` over that. The string is rendered with `tpl` and parsed as YAML, so it can template a field the schema types as integer or boolean:

```yaml
cluster:
  additionalSpecString: |
    shards: {{ .Values.extraValues.shards }}
```

Maps merge and lists replace. The escape hatch wins on conflict, including `false`, `0`, `""` and `[]`, and `null` deletes the key. `image` and `exporter.image` are the exception: an empty string there counts as unset, and `cluster.image` or `cluster.exporter.image` applies. The chart's own logic (the `replicasPerShard` default, `serviceAccountName`, the `usersSecret` checks) runs on the merged result, so a field set through the escape hatch is handled like one in `cluster.spec`. String values in the merged spec go through `tpl`. That includes the output of `additionalSpecString`, which is rendered a second time, so a literal `{{` in it needs escaping twice. See [examples/additional-spec.yaml](examples/additional-spec.yaml).

| Parameter | Description | Default |
|---|---|---|
| `cluster.spec.shards` | Shard groups | `3` |
| `cluster.spec.replicasPerShard` | Replicas per shard. Set by the chart when neither it nor the deprecated `cluster.spec.replicas` is given | `1` |
| `cluster.additionalSpec` | Map deep-merged over `cluster.spec`, for fields newer than the chart | `{}` |
| `cluster.additionalSpecString` | String rendered with `tpl`, parsed as YAML and merged over `cluster.additionalSpec` | `""` |
| `extraValues` | Free-form map for use inside `tpl` strings | `{}` |
| `metrics.podMonitor.enabled` | Create a PodMonitor for ValkeyNode exporter sidecars (Prometheus Operator CRDs) | `false` |
| `metrics.podMonitor.port` | Scrape port name on the exporter container | `metrics` |
| `fullnameOverride` | ValkeyCluster name | release name |
| `nameOverride` | `app.kubernetes.io/name` label | chart name |

### Images

The chart sets `spec.image` and `spec.exporter.image` on the ValkeyCluster. Each image is built from four parts:

| Value | Default (Valkey) | Default (exporter) |
|---|---|---|
| `cluster.image.registry` / `cluster.exporter.image.registry` | `""` | `""` |
| `cluster.image.repository` / `cluster.exporter.image.repository` | `valkey/valkey` | `oliver006/redis_exporter` |
| `cluster.image.tag` / `cluster.exporter.image.tag` | `9.0.0` | `v1.88.0` |
| `cluster.image.sha` / `cluster.exporter.image.sha` | `""` | `""` |

The parts render as `[registry/]repository[:tag][@sha256:sha]`. An empty part is left out. A `sha` with or without the `sha256:` prefix is accepted. A render without `repository`, or with neither `tag` nor `sha`, fails.

The registries default to empty so the string matches the images in the valkey-operator chart's `manager.defaultImages` (`valkey/valkey:9.0.0`). Adding `docker.io/` changes the string and rolls the pods.

`global.imageRegistry` replaces the registry of both images:

```yaml
global:
  imageRegistry: registry.example.internal
```

This renders `registry.example.internal/valkey/valkey:9.0.0`. See [`examples/private-registry.yaml`](examples/private-registry.yaml).

A non-empty `cluster.spec.image` or `cluster.spec.exporter.image` (or the same key in `cluster.additionalSpec`) is used as written. `global.imageRegistry` does not apply to it. An empty string counts as unset.

The operator falls back to its own default images (`--default-valkey-image`, `--default-exporter-image`) when `spec.image` is empty. Pinning the image in each ValkeyCluster means an operator upgrade does not change a cluster's Valkey version, so the operator and each cluster upgrade separately. To fall back to the operator's default images, set `cluster.image: null` and `cluster.exporter: null`. The chart then renders neither `spec.image` nor `spec.exporter.image`.

`cluster.image.pullPolicy` and `cluster.exporter.image.pullPolicy` set `imagePullPolicy` on the `server` and `metrics-exporter` entries of `spec.containers`. The operator merges those entries by name. An `imagePullPolicy` written on the entry in `cluster.spec.containers` wins. The exporter policy is skipped while `cluster.spec.exporter.enabled` is false.

`global.imagePullSecrets` is a list of Secret names, the same form the valkey and valkey-operator charts read when they share a parent. The names are appended to `spec.imagePullSecrets` after any in `cluster.spec` and are de-duplicated by name.

### Naming

The ValkeyCluster is named after the release, or `fullnameOverride` when set. The operator prefixes what it creates with `valkey-`, so `helm install cache ...` gives the ValkeyCluster `cache`, the headless Service `valkey-cache` and pods `valkey-cache-<shard>-<node>-0`. The other objects this chart renders use the same name.

The operator's CRD rejects names its workloads cannot carry: with StatefulSets and single-digit shard and replica indexes, 41 characters. When this chart is a subchart, the release name is the parent's. Under an alias the chart keeps the 0.4.x naming, so upgrades do not rename the cluster: `<release>-<alias>`, or just `<release>` when the release name already contains the alias. A parent can therefore depend on the chart more than once (for example as `cache` and `sessions`), as long as the release name does not contain more than one of the aliases. Without an alias, set `fullnameOverride` to keep the names apart from the parent's objects.

Releases installed before this change usually have a ValkeyCluster named `<release>-valkey-resources`; check the current name with `kubectl get valkeycluster -n <namespace>` and see [UPGRADE.md](UPGRADE.md) before upgrading them.

### Metrics (PodMonitor)

Operator pods run a `metrics-exporter` sidecar (port name `metrics`, 9121) when `cluster.spec.exporter` is enabled (operator default). This chart can create a **PodMonitor** that selects pods with `valkey.io/cluster=<ValkeyCluster name>` in the release namespace:

```yaml
metrics:
  podMonitor:
    enabled: true
    labels:
      release: prometheus
```

Every scraped series gets three labels copied from the pod labels the operator sets:

| Label | Value | Pod label |
|-------|-------|-----------|
| `valkey_cluster` | ValkeyCluster name | `valkey.io/cluster` |
| `valkey_node` | ValkeyNode name, `<cluster>-<shard>-<node>` | `app.kubernetes.io/instance` |
| `shard_index` | Shard index | `valkey.io/shard-index` |

Select a cluster with `valkey_cluster="<name>"` instead of a pod label you set yourself. `valkey_node` stays the same when the pod is replaced, while the pod name of a Deployment-backed node changes. Entries in `metrics.podMonitor.relabelings` run after these rules.

Use PodMonitor (not ServiceMonitor): node metrics are on pods, not a dedicated Service. Operator controller metrics stay on the `valkey-operator` chart ServiceMonitor.

### NetworkPolicy

Set `networkPolicy.enabled: true` to render a NetworkPolicy named after the ValkeyCluster. It selects pods with `valkey.io/cluster=<ValkeyCluster name>` and admits only what the cluster needs to run:

- the cluster's own pods on the `client` (6379) and `cluster-bus` (16379) ports
- the operator on the `client` port, so it can reconcile (`networkPolicy.operator`, default: pods labelled `app.kubernetes.io/name: valkey-operator` in any namespace)

With `metrics.podMonitor.enabled: true` it also admits the exporter port (`metrics.podMonitor.port`, default `metrics`, 9121) from any source, so Prometheus can scrape, as the valkey chart does with `metrics.enabled`. To narrow that, scrape some other way and admit the scraper through `extraIngress`.

`networkPolicy.allowExternal: true` also admits clients on the `client` port from any source. It defaults to `false`, unlike the valkey chart, so the policy admits nothing beyond the cluster until you add rules.

Egress is open by default (`networkPolicy.allowExternalEgress: true`, as in the valkey chart). With `allowExternalEgress: false` egress is limited to the cluster's own pods on `client` and `cluster-bus` and to UDP and TCP 53 in `networkPolicy.dnsNamespace` (default `kube-system`). On clusters with NodeLocal DNSCache, pods resolve through a node-local address (commonly `169.254.20.10`) that this rule does not cover; admit it with `extraEgress`:

```yaml
networkPolicy:
  allowExternalEgress: false
  extraEgress:
    - to:
        - ipBlock:
            cidr: 169.254.20.10/32
      ports:
        - port: 53
          protocol: UDP
        - port: 53
          protocol: TCP
```

Everything else, including your clients, goes in `extraIngress` and `extraEgress`. Both are lists of NetworkPolicy rules appended as they are and templated with `tpl`:

```yaml
networkPolicy:
  enabled: true
  extraIngress:
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: "{{ .Release.Namespace }}"
      ports:
        - port: client
          protocol: TCP
  extraEgress: []
```

Rules use the operator's named container ports, `client`, `cluster-bus` and `metrics`, so they follow the pods if the port numbers change. The CNI must support named ports in NetworkPolicy (Calico and Cilium do).

Set `networkPolicy.operator: null` to drop the operator rule. An empty map does not drop it: Helm merges `{}` into the default peer, which then still renders. Helm merges overrides into the default peer, so to replace it set the default's `namespaceSelector` or `podSelector` key to null alongside your own.

`extraIngress` and `extraEgress` add rules on top; Kubernetes admits a connection if any rule matches, so they can only widen what the policy allows. They are lists, so a later values file replaces them whole. `networkPolicy.labels` and `networkPolicy.annotations` go on the policy object. The policy only has an effect when the CNI enforces NetworkPolicy. See [examples/network-policy.yaml](examples/network-policy.yaml).

### Users Secret

From operator v0.10.0, every enabled user whose password type is `Secret` must name its Secret in `password.secret.name`, or `passwordSecret.name` in the deprecated `users`. The data key defaults to the username. The chart can render a Secret for them and name it on each user:

```yaml
usersSecret:
  create: true
  passwords:
    alice: change-me
```

| Value | Description | Default |
|---|---|---|
| `usersSecret.create` | Render the Secret | `false` |
| `usersSecret.name` | Secret name. Users in `acl.users` without `password.secret.name` are pointed at it | `<fullname>-users` |
| `usersSecret.annotations` | Annotations on the Secret | `{}` |
| `usersSecret.passwords` | Map of username to password. Each key becomes a data key. Values must be strings | `{}` |

Passwords must be strings. YAML reads unquoted values such as `0123`, `1.10`, `on` or very long digit strings as numbers or booleans and changes them before the chart sees them (`0123` becomes `83`), so the schema rejects them: quote them, or pass them with `--set-string`. `usersSecret.name` may use templates. The render fails when `passwords` is empty, when a password is an empty string, or when a user in `acl.users` or `users` (from `cluster.spec` or `cluster.additionalSpec`) reads a key that `passwords` does not have. A user reads the key named after it, or each key in its `password.secret.keys` (`passwordSecret.keys` in `users`). Users the operator reads no password for (`state: Disabled` or `password.type` `Any` or `Disabled` in `acl.users`; `nopass: true`, `resetpass: true` or `enabled: false` in `users`), and users that name another Secret, are not checked. The chart sets `password.secret.name` to this Secret on every other `acl.users` entry that does not set it. In `users` it sets `passwordSecret.name` only when `usersSecret.name` is set, because operator v0.10.0 rejects a change to a stored `users` list. Passwords in values files are stored in plain text in the release, so supply them from a secrets tool rather than committing them. See [examples/users-secret.yaml](examples/users-secret.yaml).

To use a Secret you manage yourself, leave `usersSecret.create: false` and set `cluster.spec.acl.users[].password.secret.name` (see [examples/users-acl.yaml](examples/users-acl.yaml)).

Turning `usersSecret.create` off makes Helm delete the Secret on the next upgrade. The operator then keeps each cluster's current ACL and reports `Degraded` with reason `UsersACLUnresolved` until the Secret exists again. To keep the Secret and manage it yourself:

1. Add `helm.sh/resource-policy: keep` to `usersSecret.annotations` and upgrade once.
2. In the upgrade that turns `create` off, name the Secret on each user the chart filled it in for. The chart stops adding the name, and operator v0.10.0 rejects an enabled `acl.users` entry without one, and any change to a stored `users` list:
   - in `cluster.spec.acl.users`, set `password.secret.name` on each enabled user of type `Secret` that names no Secret;
   - in `cluster.spec.users`, only when `usersSecret.name` is set, set `passwordSecret.name` to that name on the same users.

   Users that already name another Secret keep it.

To move `acl.users` to a different Secret, create it, then point `password.secret.name` at it. A `users` list cannot change on operator v0.10.0: move it to `acl.users` first, as [UPGRADE.md](UPGRADE.md) describes.

**Release model:** one logical workload per Helm release. v0.1 only renders `ValkeyCluster`. When more kinds land, the chart will keep that model (enable the kinds you need for that one workload; multiple independent clusters remain multiple releases).

### ServiceAccount

Set `serviceAccount.create: true` to render a ServiceAccount (named `serviceAccount.name`, default the chart fullname) and run the Valkey pods as it. The operator reads `spec.serviceAccountName` (operator v0.8.0+) and the ServiceAccount must exist in the release namespace before the pods start. Helm installs it first.

```yaml
serviceAccount:
  create: true
  annotations:
    example.com/role: reader
```

| Value | Description | Default |
|-------|-------------|---------|
| `serviceAccount.create` | Render the ServiceAccount | `false` |
| `serviceAccount.name` | ServiceAccount name; may use templates | chart fullname |
| `serviceAccount.annotations` | Annotations on the ServiceAccount | `{}` |
| `serviceAccount.labels` | Labels on the ServiceAccount, merged over the chart labels | `{}` |
| `serviceAccount.automount` | Mount the API token into pods. Set on the ServiceAccount the chart creates; with `create: false`, the existing ServiceAccount's own setting applies | `false` |

Wiring: when `serviceAccount.create` is true or `serviceAccount.name` is set, and the merged spec (`cluster.spec` plus `cluster.additionalSpec`) has no `serviceAccountName`, the chart sets `spec.serviceAccountName` to the ServiceAccount name. An explicit `serviceAccountName` in `cluster.spec` or `cluster.additionalSpec` always wins. With `create: true` it must name the chart's ServiceAccount, otherwise the render fails, because the created ServiceAccount would go unused. Set only `serviceAccount.name` (with `create: false`) to use a ServiceAccount that already exists.

Setting `serviceAccount.create` back to `false` while `serviceAccount.name` still names the chart's ServiceAccount makes Helm delete it on the next upgrade, but the ValkeyCluster keeps referencing it, so new Valkey pods fail to start. To take the ServiceAccount over, add `helm.sh/resource-policy: keep` to `serviceAccount.annotations` and upgrade once before turning `create` off. If `serviceAccount.name` was empty, set it to the ServiceAccount's name in the same change: with `create: false` and no name, the chart stops setting `spec.serviceAccountName`.

Kubernetes decides whether to mount the API token when a pod is created, so a change to `serviceAccount.automount` reaches the Valkey pods only once they are recreated. The operator does not roll them for it.

### Extra objects

`extraObjects` renders additional Kubernetes objects with the release, for example a ConfigMap or Secret that `cluster.spec` references. It is a map so each key can be overridden or removed per environment. Each value is an object or a multi-line string, and is rendered through Helm `tpl` with the root context. Set a key to `null` to drop an entry inherited from another values file. Entries render in key order. No namespace is injected, so set `metadata.namespace` when the object must live elsewhere. Labels and annotations are not included too, these can be templated out in your objects too.

```yaml
extraObjects:
  settings:
    apiVersion: v1
    kind: ConfigMap
    metadata:
      name: '{{ include "valkey-resources.fullname" . }}-settings'
    data:
      release: '{{ .Release.Name }}'
```

An object entry is converted to YAML first and then rendered, so a template inside a quoted value is substituted inside those quotes. If the value can contain a quote character, as in `o'neil`, the result is invalid YAML. Use the string form for such values and quote them in the template with `quote`, which escapes quote characters (`squote` does not):

```yaml
extraObjects:
  owner: |
    apiVersion: v1
    kind: ConfigMap
    metadata:
      name: '{{ include "valkey-resources.fullname" . }}-owner'
    data:
      owner: {{ .Values.extraValues.owner | quote }}
```

See [`examples/extra-objects.yaml`](examples/extra-objects.yaml).

## Updating the CRD schema

`values.schema.json` is maintained by hand. When `appVersion` changes, compare the new `valkeyclusters` CRD (`valkey-operator/crd-bases/valkey.io_valkeyclusters.yaml`) with the `cluster.spec` part of the schema, and apply each added, removed or changed field to both the schema and the commented listing in `values.yaml`. Follow the existing rules: every type also allows `null`, enums list `null`, operator-owned objects set `"additionalProperties": false`, and Kubernetes types embedded in the spec (`resources`, `containers`, `imagePullSecrets`, `podSecurityContext`, `exporter.resources`, `exporter.securityContext`, `scheduling.affinity`, `scheduling.tolerations`, `scheduling.topologySpreadConstraints`, `scheduling.nodeSelector`, `podMetadata.labels`, `podMetadata.annotations`, `config`) stay open objects or arrays. Leave out the CRD's `pattern`s, because Helm validates templated strings before `tpl` renders them.

When the `valkey-operator` chart's `manager.defaultImages` changes, decide whether to bump `cluster.image` and `cluster.exporter.image` to match. A release that raises the default tag upgrades Valkey for every user who does not pin it.

## Uninstall

```bash
helm uninstall my-cluster -n valkey
```

Deletes the ValkeyCluster. Child objects are garbage collected by the operator.
PVCs follow the cluster persistence reclaim policy.

## Related charts

| Chart | Role |
|---|---|
| [valkey](../valkey/) | Standalone/replication without operator |
| [valkey-operator](../valkey-operator/) | Installs the operator |
| **valkey-resources** | Operator managed CRs |
