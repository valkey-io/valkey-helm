# Changelog

## 1.0.0-rc1

- Valkey Operator version defaults to v1.0.0-rc1, a release candidate. See the [v1.0.0-rc1 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v1.0.0-rc1) for the upstream changes. Helm installs this chart only with `--version 1.0.0-rc1` or `--devel`.
- The CRDs are the v1.0.0-rc1 CRDs. The ValkeyCluster CRD serves `valkey.io/v1alpha1`, now deprecated, and `valkey.io/v1beta1`, and stores `v1beta1`. The README and install notes use `v1beta1`.
- New `rbac.aggregateClusterRoles` value, default `true`. When `false`, the admin, editor and viewer ClusterRoles for the Valkey custom resources are created without the labels that aggregate them into the built-in `admin`, `edit` and `view` ClusterRoles, so you bind them to chosen subjects. Values reused from an earlier chart keep the labels. See [Aggregated ClusterRoles](README.md#aggregated-clusterroles).
- New `extraVolumes` and `extraVolumeMounts` values, for the operator pod and the manager container. With `serviceAccount.automount: false`, the pod now also sets `automountServiceAccountToken: false`, and the operator needs its token mounted through these values. See [Mounting the ServiceAccount token explicitly](README.md#mounting-the-serviceaccount-token-explicitly).
- The CRDs move from `crds/` to `crd-bases/` and render from `templates/crds.yaml`, so `helm upgrade` upgrades them. New values `crds.enabled` (default `true`), `crds.keep` (default `true`, adds `helm.sh/resource-policy: keep`) and `crds.annotations`. `helm install --skip-crds` no longer leaves the CRDs out; set `crds.enabled: false` instead. Under Argo CD, set `crds.annotations` to `argocd.argoproj.io/sync-options: Prune=false` to stop it pruning the CRDs. With several releases in one cluster, only one installs the CRDs and the others set `crds.enabled: false`.

> **Note:** A release installed from chart 0.10.1 or earlier needs Helm ownership metadata on its CRDs, or the upgrade fails. With Helm 3.17 or later, upgrade once with `--take-ownership`. `helm rollback` to 0.10.x keeps the 1.0 CRDs. See [UPGRADE.md](UPGRADE.md).

## 0.10.1

- New `rbac.namespaced` value, default `false`. When `true`, the chart binds the manager ClusterRole with a RoleBinding in each namespace in `manager.watchNamespaces` and omits the manager ClusterRoleBinding, so the operator has its manager permissions only in the namespaces it watches. It requires a non-empty `manager.watchNamespaces`, and each of those namespaces must exist before install or upgrade. See [Namespace-scoped RBAC](README.md#namespace-scoped-rbac).

## 0.10.0

- Valkey Operator version defaults to v0.10.0. See the [v0.10.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.10.0) for the upstream changes.
- The ClusterRole grants `get` and `patch` on `pods/status`. The operator uses them to set the `valkey.io/initial-sync-complete` readiness gate on each Valkey pod. Without them, the first pod the upgrade replaces stays not Ready and the roll stops there.

> **Note:** CRDs are not upgraded automatically by Helm. Apply both v0.10.0 CRDs before upgrading the chart. With the old CRDs, the operator updates ValkeyNodes in a loop and a new cluster gets no pods. See [UPGRADE.md](UPGRADE.md).

## 0.9.0

- Valkey Operator version defaults to v0.9.0. See the [v0.9.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.9.0) for the upstream changes.
- New values `manager.defaultImages.valkey` and `manager.defaultImages.exporter`, passed to the operator as `--default-valkey-image` and `--default-exporter-image`. The v0.9.0 operator exits at startup without them. The defaults are the images v0.8.0 had built in, so the upgrade does not change the image of any cluster. The same flags in `manager.args` come later on the command line and take precedence. An upgrade with `--reuse-values`, whose reused values lack `manager.defaultImages`, gets the same two images.

> **Note:** CRDs are not upgraded automatically by Helm. Apply both v0.9.0 CRDs before upgrading the chart. With the old ValkeyNode CRD, the operator runs `ACL LOAD` on every Valkey node every 30 seconds, and `networking.perNodeServices` never reaches the ValkeyNodes. See [UPGRADE.md](UPGRADE.md).

## 0.8.0

- Valkey Operator version defaults to v0.8.0. See the [v0.8.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.8.0) for the upstream changes.
- The ClusterRole grants `get` on `serviceaccounts`. The operator uses it to check that the ServiceAccount named in a ValkeyCluster's `spec.serviceAccountName` exists.

> **Note:** CRDs are not upgraded automatically by Helm. Apply both v0.8.0 CRDs before upgrading the chart. With the old ValkeyNode CRD, `podMetadata` and `serviceAccountName` are dropped from each ValkeyNode and never reach the pods. See [UPGRADE.md](UPGRADE.md).

## 0.7.0

- Valkey Operator version defaults to v0.7.1. See the [v0.7.0](https://github.com/valkey-io/valkey-operator/releases/tag/v0.7.0) and [v0.7.1](https://github.com/valkey-io/valkey-operator/releases/tag/v0.7.1) release notes for the upstream changes.
- The ClusterRole grants `delete` on `pods`. The operator uses it to replace a pod its StatefulSet can no longer replace.

> **Note:** CRDs are not upgraded automatically by Helm. Apply the v0.7.1 CRDs before upgrading the chart, or the operator cannot finish the upgrade roll. See [UPGRADE.md](UPGRADE.md).

## 0.6.0

- Valkey Operator version defaults to v0.6.0. See the [v0.6.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.6.0) for the upstream changes.

> **Note:** CRDs are not upgraded automatically by Helm. See [UPGRADE.md](UPGRADE.md) for manual steps required before upgrading to this version.

## 0.5.0

- Valkey Operator version defaults to v0.5.0. See the [v0.5.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.5.0) for the upstream changes.

> **Note:** CRDs are not upgraded automatically by Helm. See [UPGRADE.md](UPGRADE.md) for manual steps required before upgrading to this version.

## 0.4.1

### Changed

- Add log level configuration example to valkey-operator deployment.

## 0.4.0

- Valkey Operator version defaults to v0.4.0. See the [v0.4.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.4.0) for the upstream changes.

> **Note:** CRDs are not upgraded automatically by Helm. See [UPGRADE.md](UPGRADE.md) for manual steps required before upgrading to this version.

## 0.3.2

### Added

- Add optional `priorityClassName` field to the valkey-operator Deployment so the operator pods can be assigned a PriorityClass and protected from eviction under resource pressure.

## 0.3.1

### Added

- Add optional Prometheus ServiceMonitor support for the valkey-operator metrics endpoint.

## 0.3.0

### Added

- Add `podSecurityContext` field to ValkeyCluster and ValkeyNode CRDs
- Add `metrics.exporter.securityContext` field to ValkeyCluster CRD to override the SecurityContext applied to the exporter sidecar

### Changed

- Valkey Operator version defaults to v0.3.0. See the [v0.3.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.3.0) for the upstream changes.
- `spec.shards` is now required on ValkeyCluster resources; manifests that omit it will be rejected after the CRD upgrade

> **Note:** CRDs are not upgraded automatically by Helm. See [UPGRADE.md](UPGRADE.md) for manual steps required before upgrading to this version.

## 0.2.8

### Changed

- terminationGracePeriodSeconds is omitted from configuration by default and uses kubernetes default (30s) unless overridden.

### Fixed

- Added configurability for terminationGracePeriodSeconds.

## 0.2.7

### Added

- Add metrics auth RBAC (metrics-auth-role, metrics-reader-role) support to the valkey-operator chart. The metrics RBAC is only rendered when `metrics.enabled` and `metrics.secure` are both true, since the operator only issues TokenReviews/SubjectAccessReviews under secure serving. This avoids leaving orphaned cluster-scoped RBAC when metrics are disabled or served insecurely.

## 0.2.6

### Added

- Add aggregated admin/editor/viewer ClusterRoles for the Valkey CRDs (gated by `rbac.create`).

## 0.2.5

### Added

- Add optional `topologySpreadConstraints` support for the valkey-operator Deployment.

## 0.2.4

### Added

- Support templated values in `manager.watchNamespaces` for NetworkPolicy egress rules.

## 0.2.3

### Fixed

- Add namespace field in PodDisruptionBudget

## 0.2.2

### Added

- New value `networkPolicy` to attach a NetworkPolicy to the operator pod.
  - Nothing is rendered unless set, preserving existing behavior.
  - Once opted in, the operator's required egress (DNS, Kubernetes API server, and managed Valkey pods on the Valkey port) is injected automatically so reconciliation keeps working under egress lockdown. The Valkey rule targets `manager.watchNamespaces` (all namespaces when empty).
  - Tunable via `networkPolicy.defaultEgressRules` (default `true`), `valkeyPort` (`6379`), `apiServerPort` (`6443`), and `dnsNamespace` (`kube-system`).
  - Supports `ingress`, `egress` (merged with the defaults), `labels`, and `annotations`; `policyTypes` is derived from the rules in effect.

## 0.2.1

### Added

- Add optional PodDisruptionBudget support for the valkey-operator Deployment.

## 0.2.0

### Added

- Add `topologySpreadConstraints`, `imagePullSecrets`, and `podDisruptionBudget` fields to ValkeyCluster CRD.
- Add `config`, `imagePullSecrets`, and `topologySpreadConstraints` fields to ValkeyNode CRD.
- Add `poddisruptionbudgets` permissions to ClusterRole RBAC.
- New value `manager.watchNamespaces`
  - Accepts a list of templatable namespaces that will be passed to `--watch-namespace` on the operator

> **Note:** CRDs are not upgraded automatically by Helm. See [UPGRADE.md](UPGRADE.md) for manual steps required before upgrading to this version.

### Changed

- Valkey Operator version defaults to v0.2.0

## 0.1.1

### Fixed

- Update CRDs and RBAC to match valkey-operator v0.1.0.
  - Add persistence field and CEL validation rules to both CRDs.
  - Add serverConfigHash field to ValkeyNode CRD.
  - Add persistentvolumeclaims to ClusterRole RBAC.

## 0.1.0

Initial release.
