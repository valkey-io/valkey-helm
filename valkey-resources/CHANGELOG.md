# Changelog

## 1.0.0

### Added

- `cluster.spec.failover.failback`, with `mode` and `quietPeriodSeconds`, new in operator v1.0.0. Failback hands each shard's primary role back to its `node-index=0` member after a failover. It is off by default.
- `cluster.image` and `cluster.exporter.image` (`registry`, `repository`, `tag`, `sha`) set `spec.image` and `spec.exporter.image`, rendered as `[registry/]repository[:tag][@sha256:sha]`. The defaults are `valkey/valkey:9.0.0` and `oliver006/redis_exporter:v1.88.0`, the images in the operator chart's `manager.defaultImages`. `global.imageRegistry` replaces the registry of both. A non-empty `cluster.spec.image` or `cluster.spec.exporter.image` wins over these values and over `global.imageRegistry`. See [Images in the ValkeyCluster](UPGRADE.md#images-in-the-valkeycluster).
- `global.imagePullSecrets` is appended to `spec.imagePullSecrets`, de-duplicated by name. A parent chart that already sets it now rolls the pods on upgrade: see [UPGRADE.md](UPGRADE.md#globalimagepullsecrets).
- `cluster.image.pullPolicy` and `cluster.exporter.image.pullPolicy` set `imagePullPolicy` on the `server` and `metrics-exporter` containers. An explicit `imagePullPolicy` on the container entry wins, and the exporter policy is skipped while the exporter is disabled.

### Changed

- `appVersion` defaults to operator **v1.0.0** (up from v0.10.0), and the chart renders the ValkeyCluster as `valkey.io/v1beta1`. Upgrade the `valkey-operator` chart to 1.0.0 first, which installs CRDs that serve `v1beta1`. The `v1beta1` schema matches `v1alpha1`, so values need no change. See the [v1.0.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v1.0.0) and [UPGRADE.md](UPGRADE.md).
- `cluster.spec` is validated against the v1.0.0 CRD. `shards` accepts at most 16384.
- The chart now renders `spec.image` and `spec.exporter.image`. With the operator chart's default images, the strings match and no pod rolls. A chart release that bumps the default image tag upgrades Valkey for users who do not set `cluster.image.tag`.
- `cluster` accepts `image` and `exporter` beside `annotations`, `labels`, `spec`, `additionalSpec` and `additionalSpecString`.
- In `cluster.additionalSpec` and `cluster.additionalSpecString`, an empty string for `image` or `exporter.image` counts as unset, and `cluster.image` or `cluster.exporter.image` applies.

## 0.7.0

### Changed

- `appVersion` defaults to operator **v0.10.0** (up from v0.9.0). Upgrade the `valkey-operator` chart to 0.10.0 and apply both v0.10.0 CRDs first. See the [v0.10.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.10.0).
- **Breaking:** with `usersSecret.create`, the chart sets `password.secret.name` to its Secret on every enabled `cluster.spec.acl.users` entry whose password type is `Secret` and that names no Secret, and the render fails when such a user reads a key that `usersSecret.passwords` lacks. Operator v0.10.0 no longer defaults a user's Secret to `<cluster>-users`, and rejects an enabled user without one. With the default `usersSecret.name`, that is the Secret and key the operator read before, so the generated ACL does not change. With a custom `usersSecret.name`, 0.6.0 left these users reading `<fullname>-users`, and 0.7.0 points them at `usersSecret.name`: to keep the old Secret, set `password.secret.name: <fullname>-users` on them before upgrading. See [UPGRADE.md](UPGRADE.md).
- **Breaking:** `cluster.spec` is validated against the ValkeyCluster CRD at the chart's `appVersion` (v0.10.0). A key the CRD does not have, at any level the operator owns, now fails the render with a schema error instead of being pruned by the API server. Move CRD fields newer than the chart to `cluster.additionalSpec`. A templated string on a field typed as integer, boolean or enum also fails now, because validation runs before `tpl`: set that field through `additionalSpec` or `additionalSpecString`. Values that use only v0.9.0 fields render as in 0.6.0, apart from the `usersSecret` change above. See [UPGRADE.md](UPGRADE.md).
- `cluster` accepts only `annotations`, `labels`, `spec`, `additionalSpec` and `additionalSpecString`.
- Kubernetes types embedded in the spec (`resources`, `affinity`, `tolerations`, `topologySpreadConstraints`, `containers`, `config` and similar) stay open and accept any content. Every field also accepts `null`.

### Added

- `cluster.additionalSpec` is deep-merged over `cluster.spec`, and `cluster.additionalSpecString` (a string rendered with `tpl` and parsed as YAML) over that. Maps merge, lists replace, and the escape hatch wins, including `false`, `0`, `""` and `[]`. `null` deletes the key. The chart's own logic (`replicasPerShard` default, `serviceAccountName`, `usersSecret`) runs on the merged result. See [`examples/additional-spec.yaml`](examples/additional-spec.yaml).
- `values.yaml` documents every ValkeyCluster field as commented-out YAML.
- The schema and `values.yaml` cover the v0.10.0 fields `cluster.spec.probes` and `cluster.spec.acl.systemUsers.passwordRotation`.

## 0.6.0

### Changed

- `appVersion` defaults to operator **v0.9.0** (up from v0.8.0). Upgrade the `valkey-operator` chart and apply both v0.9.0 CRDs first. See the [v0.9.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.9.0).
- `values.yaml` no longer sets `cluster.spec.replicas: 1`, which operator v0.9.0 deprecates. The chart sets `replicasPerShard: 1` when `cluster.spec` gives neither `replicas` nor `replicasPerShard`. A release that relied on the default moves from `replicas: 1` to `replicasPerShard: 1` on upgrade from 0.5.x, and its pods are not replaced. An upgrade from 0.4.x can also rename the ValkeyCluster: see the 0.5.0 entry. Values that set `cluster.spec.replicas` render as before.
- The examples use `replicasPerShard` and `acl.users`, so they need operator v0.9.0.

### Notes

- New fields can be set through the `cluster.spec` drop-in:
  - `replicasPerShard` replaces `replicas`. A spec cannot set both: to move, set `replicasPerShard` and remove `replicas` in the same upgrade. With `helm upgrade --reuse-values` the previous `replicas` carries over, including the old default of 1. Passing `--set cluster.spec.replicas=null` as well removes the old default, but Helm keeps a `replicas` the previous release set itself. For that case edit the output of `helm get values` and pass it with `-f`, or use `--reset-then-reuse-values` with the same two `--set` flags.
  - `acl.users` replaces `users`. A spec cannot set both.
  - `networking.tls.clientAuth.ca` names the CA bundle that client certificates are verified against.
  - `networking.perNodeServices` creates a ClusterIP Service for each Valkey node.
- A ValkeyCluster that still sets `replicas` or `users` reports a `ConfigurationWarning` condition with reason `DeprecatedField`.
- `usersSecret` checks `cluster.spec.users` only. With `acl.users` the rendered Secret works under its default name, without the password check and without the `usersSecret.name` redirect. See the README.
- Upgrading the operator rolls every cluster once and turns the Valkey `default` user off unless the cluster declares it. See the operator chart's [UPGRADE.md](../valkey-operator/UPGRADE.md).

## 0.5.0

### Changed

- **Breaking:** the ValkeyCluster and the other rendered objects are named after the release (`<release>`) instead of `<release>-valkey-resources`. `fullnameOverride` still takes precedence. Upgrading a release whose ValkeyCluster is named `<release>-valkey-resources` (or `<release>-<nameOverride>`) renames it: Helm replaces it with a new, empty cluster that does not reuse the old volumes. Releases whose name already contained the chart name kept their release name and are not affected. Aliased subchart copies keep their 0.4.x names (`<release>-<alias>`, or `<release>` when the release name contains the alias) and are not renamed. Before upgrading, set `fullnameOverride` to the current name from `kubectl get valkeycluster -n <namespace>`; see [UPGRADE.md](UPGRADE.md).

### Added

- Optional `NetworkPolicy` (`networkPolicy.enabled`). It admits only what the cluster needs (its own pods and the operator) on the operator's named ports `client` and `cluster-bus`; everything else goes in `extraIngress` and `extraEgress`, templated with `tpl`. `allowExternal: true` admits clients from any source, and `allowExternalEgress: false` limits egress to the cluster's own pods and DNS. `allowExternal`, `allowExternalEgress`, `extraIngress`, `extraEgress`, `dnsNamespace`, `labels` and `annotations` follow the valkey and valkey-operator charts. Off by default.
- Optional `serviceAccount` values render a ServiceAccount and set `spec.serviceAccountName` on the ValkeyCluster. An explicit `cluster.spec.serviceAccountName` wins.
- `usersSecret` values render the Secret `<fullname>-users` that the operator reads ACL user passwords from. Off by default. The render fails when a user in `cluster.spec.users` has no password in it, and a renamed Secret (`usersSecret.name`) is set as `passwordSecret.name` on users that do not set one.
- `extraObjects` map renders extra Kubernetes objects with the release. Each entry is an object or a multi-line string, rendered through `tpl`. Set an entry to `null` to drop it.

## 0.4.0

### Changed

- `appVersion` defaults to operator **v0.8.0** (up from v0.7.1). Upgrade the `valkey-operator` chart and apply both v0.8.0 CRDs first. See the [v0.8.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.8.0).

### Notes

- No breaking ValkeyCluster API changes. The new fields can be set through the `cluster.spec` drop-in:
  - `serviceAccountName` for the ServiceAccount the Valkey pods run as. It must already exist in the release namespace.
  - `podMetadata.labels` and `podMetadata.annotations` for labels and annotations on every Valkey pod.
- The operator now rejects a ValkeyCluster name longer than its StatefulSets can carry: 41 characters with `workloadType: StatefulSet` and single-digit indexes. The chart names the ValkeyCluster `fullnameOverride` if set, else `<release>-valkey-resources` (just `<release>` when the release name already contains `valkey-resources`). The suffix takes 17 characters, so with the default naming a release name of up to 24 characters fits.
- Upgrading the operator does not roll pods.

## 0.3.0

### Changed

- `appVersion` defaults to operator **v0.7.1** (up from v0.6.0). Upgrade the `valkey-operator` chart and apply the v0.7.1 CRDs first. See the [v0.7.0](https://github.com/valkey-io/valkey-operator/releases/tag/v0.7.0) and [v0.7.1](https://github.com/valkey-io/valkey-operator/releases/tag/v0.7.1) release notes.

### Notes

- No breaking ValkeyCluster API changes. The new fields can be set through the `cluster.spec` drop-in:
  - `networking.tls.clientAuth` (`mode`, `certificateUser`) for mTLS and certificate-based ACL users.
  - `networking.discovery.preferredEndpointType: Hostname` and `networking.clusterDomain` for hostname announce.
  - `networking.tls.serverName` for the name the operator verifies.
  - `config.cluster-node-timeout`, now user-settable. The operator no longer sets it to 2000 ms, so existing clusters move to the Valkey default of 15000 ms on upgrade.
- Upgrading the operator rolls every ValkeyCluster once.

## 0.2.0

### Changed

- `appVersion` defaults to operator **v0.6.0** (up from v0.4.0). Workloads created from this chart must target a cluster whose ValkeyCluster CRD matches v0.6.0 (install or upgrade the `valkey-operator` chart / CRDs first). See the [v0.6.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.6.0).
- Reworked [`examples/scheduling-zone-spread.yaml`](examples/scheduling-zone-spread.yaml) to use the first-class `scheduling.zone.spread` API (added in operator v0.5.0) instead of hand-written `topologySpreadConstraints`. The operator now owns the emitted constraints, and the example uses `shard.mode: Preferred` for soft, zone-aware placement.

Breaking ValkeyCluster API change that matters for `cluster.spec` drop-in values:

- TLS certificate reference moved from `spec.networking.tls.certificate.secretName` to `spec.networking.tls.certificates.server.secretName`. Update TLS-enabled clusters accordingly.

### Notes

- This release skips operator v0.5.0. If upgrading from a chart release on appVersion v0.4.0, note that v0.5.0 first moved `spec.tls` to `spec.networking.tls`; v0.6.0 then moved `certificate` to `certificates.server`. Both changes are reflected in the current examples and values.
- Operator v0.5.0 also added the `scheduling.zone.spread` and `scheduling.zone.pinning` axes (zone-aware placement mirroring `scheduling.node.spread`). The `scheduling-zone-spread.yaml` example uses `zone.spread`; `zone.spread` and `zone.pinning` are mutually exclusive.

## 0.1.3

### Added

- Example values under [`examples/`](examples/): minimal topology, `scheduling.node.spread`, zone topology spread, TLS secret ref, persistence, PodMonitor, and ACL users.
- Index and usage notes in [`examples/README.md`](examples/README.md).

### Notes

- Helm unittest smoke renders for the examples directory are deferred to a follow-up.

## 0.1.2

### Changed

- `appVersion` defaults to operator **v0.4.0**. Workloads created from this chart must target a cluster whose ValkeyCluster CRD matches v0.4.0 (install or upgrade the `valkey-operator` chart / CRDs first). See the [v0.4.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.4.0).

Breaking ValkeyCluster API changes in operator v0.4.0 that matter for `cluster.spec` drop-in values:

- Placement fields live under `cluster.spec.scheduling` (`affinity`, `nodeSelector`, `tolerations`, `topologySpreadConstraints`, `priorityClassName`). Top-level copies of those fields are gone.
- Node host spread: `cluster.spec.scheduling.node.spread.{shard,primaries,pods}.mode` (`Disabled` | `Preferred` | `Required`). Defaults are opt-in (`Disabled`). Prefer this over a bare hostname topology spread for shard anti-colocation.
- `cluster.spec.podDisruptionBudget` is an object, e.g. `{ mode: Cluster }` or `{ mode: Disabled }` (no longer a bare string `Managed` / `Disabled`).

## 0.1.1

### Added

- Optional Prometheus Operator PodMonitor for ValkeyNode `metrics-exporter` sidecars (`metrics.podMonitor`). Selector uses `valkey.io/cluster` matching the ValkeyCluster name.

## 0.1.0

### Added

- Initial `valkey-resources` chart: one `ValkeyCluster` per release via `cluster.spec` drop-in.
- Helm `tpl` on `cluster.spec`, labels, and annotations; top-level `extraValues` for template helpers.
- Unit tests, values schema, release and unittest CI wiring.
