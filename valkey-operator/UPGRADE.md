# Upgrade

## From 0.10.x to 1.0.0-rc1

Chart 1.0.0-rc1 installs operator v1.0.0-rc1, a release candidate. Helm skips prerelease charts unless you pass `--version 1.0.0-rc1` or `--devel`. Read the [v1.0.0-rc1 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v1.0.0-rc1) before upgrading.

### Before upgrading

- Run the check in the [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v1.0.0-rc1#check-specs) against your ValkeyClusters and fix what it lists. The 1.0 CRD adds rules that a cluster stored by v0.10.0 can already break.
- The upgrade rolls every ValkeyCluster with the exporter enabled once, one node at a time. If a cluster pins `spec.exporter.image`, it must be `oliver006/redis_exporter` v1.65.0 or later.
- The operator now logs JSON at info level. To keep the previous console output at debug level, add `--zap-devel` to `manager.args`.
- If the release sets `image.tag`, the upgrade keeps it. Remove it from your values, or pass `--reuse-values --set image.tag=` with the upgrade.

### CRDs

The CRDs move from `crds/` into the chart's templates, so Helm upgrades them from now on. The CRDs a 0.10.x or earlier release installed from `crds/` carry no Helm ownership metadata, and the upgrade fails with `invalid ownership metadata` until they do.

With Helm 3.17 or later (including Helm 4), pass `--take-ownership` once and Helm adds the metadata:

```console
helm upgrade <release-name> valkey/valkey-operator -n <release-namespace> --take-ownership
```

`--take-ownership` adopts every existing object the chart renders, not only the CRDs, so use it only for this upgrade. Later upgrades need no flag.

With an older Helm, add the metadata before upgrading, with your release name and namespace:

```console
for crd in valkeyclusters.valkey.io valkeynodes.valkey.io; do
  kubectl label --overwrite crd "$crd" app.kubernetes.io/managed-by=Helm
  kubectl annotate --overwrite crd "$crd" meta.helm.sh/release-name=<release-name> meta.helm.sh/release-namespace=<release-namespace>
done
```

`--overwrite` lets the same commands re-point CRDs that an earlier release kept, for example before installing under a different release name or namespace.

Then upgrade the chart as usual. The CRDs get `helm.sh/resource-policy: keep` (`crds.keep`), so a later `helm uninstall` leaves them and every ValkeyCluster in place.

With several releases of the chart in one cluster, only one of them can own the CRDs. Add the metadata for that release only, and set `crds.enabled: false` on every other release before upgrading it. See [Multiple operator installations](README.md#multiple-operator-installations).

To keep managing the CRDs yourself, set `crds.enabled: false` instead. The upgrade then leaves the existing CRDs alone and needs no labels or annotations. `--skip-crds` no longer leaves the CRDs out, so a release installed with `--skip-crds` must set `crds.enabled: false` before this upgrade.

CRDs you applied by hand, including the v1.0.0-rc1 CRDs from the release notes, also lack this metadata and need the same step.

The ValkeyCluster CRD now serves `valkey.io/v1alpha1`, which is deprecated, and `valkey.io/v1beta1`, and stores `v1beta1`. It is about 600 KB of YAML, more than the 256 KiB annotation that a client-side `kubectl apply` writes. `helm upgrade` does not write that annotation. Argo CD does unless it applies server-side, so under Argo CD set:

```yaml
crds:
  annotations:
    argocd.argoproj.io/sync-options: ServerSideApply=true,Prune=false
```

### Rolling back

`helm rollback` to the 0.10.x revision returns the operator to v0.10.0 and leaves the 1.0 CRDs in place. Chart 0.10.x has no CRD templates, and `crds.keep` stops Helm deleting them. The v0.10.0 operator runs against the 1.0 CRD: it rolls every ValkeyCluster with the exporter enabled once more and logs a `v1alpha1` deprecation warning on each request. A later `helm upgrade` to 1.0.0-rc1 needs no flag.

Do not apply the v0.10.0 CRDs. The API server refuses them once `v1beta1` is in the CRD's `status.storedVersions`, which happens as soon as the 1.0 CRD is applied.

## From 0.9.x to 0.10.0

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.
With the v0.9 CRDs, or with only the new ValkeyCluster CRD, the v0.10 operator updates ValkeyNodes in a loop. Every cluster stays in `Reconciling/UpdatingNodes`, a new cluster gets ValkeyNodes but no pods, and `spec.probes` never reaches the pods.

Before upgrading, check your ValkeyClusters for specs that the new validation rules reject: `spec.config` keys that are not lowercase or that the operator owns, and enabled users that do not name their password Secret. Clusters that break a rule keep running, but cannot add nodes or change `spec.config` until they are fixed. The [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.10.0) have a command that lists them and the fix for each.

Run these commands to update the CRDs before applying the upgrade. `--force-conflicts` is needed because Helm owns the CRD fields it installed:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.10.0/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.10.0/config/crd/bases/valkey.io_valkeynodes.yaml
```

If the release sets `image.tag`, a plain `helm upgrade` keeps the stored value. Pass your full values file with the tag removed or set to v0.10.0, or add `--reuse-values --set image.tag=` to the upgrade command.

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.10.0 -n <namespace>
```

If the CRDs are applied after the chart upgrade, restart the operator Deployment afterwards. An operator that was running when the CRDs changed keeps updating ValkeyNodes in a loop until it restarts.

The chart's ClusterRole now grants `get` and `patch` on `pods/status`, for the readiness gate the operator sets on each Valkey pod once it has its shard's data. If you replace the chart's ClusterRole with your own, add both verbs, or the upgrade roll stops at the first pod.

The API server now rejects a new or changed `spec.replicas` or `spec.users`. A cluster that already stores them keeps running. To change its replica count or users, first remove `spec.replicas` in the same update that sets `spec.replicasPerShard` to the stored count, and `spec.users` in the same update that lists every user under `spec.acl.users`.

The upgrade rolls every ValkeyCluster once, one node at a time, and renames the operator-managed Secrets from `internal-<cluster>-*` to `valkey-<cluster>-*`. A shard with no replica and no persistence loses its data in that roll. See the [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.10.0) for details.

## From 0.8.x to 0.9.0

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.
The v0.9 operator records the ACL revision each Valkey node has loaded in the ValkeyNode status. The v0.8 ValkeyNode CRD does not have that field, so the API server drops it and the operator runs `ACL LOAD` on every Valkey node about every 30 seconds. The old CRD also drops `networking.perNodeServices` from each ValkeyNode: the ValkeyCluster accepts the field, but no per-node Service is created.

Run these commands to update the CRDs before applying the upgrade. `--force-conflicts` is needed because Helm owns the CRD fields it installed:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.9.0/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.9.0/config/crd/bases/valkey.io_valkeynodes.yaml
```

Before upgrading the chart, check three things:

- The upgrade turns the Valkey `default` user off on every cluster that does not declare it, and closes the connections logged in as `default`, which includes clients that never authenticate. To keep an open `default`, declare it in each ValkeyCluster's `spec.users` first. The [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.9.0) have the snippet.
- If the release sets `image.tag`, a plain `helm upgrade` keeps the stored value. Pass your full values file with the tag removed or set to v0.9.0 or later, or add `--reuse-values --set image.tag=` to the upgrade command. `--set` without `--reuse-values` resets every other stored value to the chart default. The chart now passes `--default-valkey-image` and `--default-exporter-image`, and an older operator exits on flags it does not know.
- The operator now sets `allowPrivilegeEscalation: false` on the Valkey and exporter containers. If a custom image needs privilege escalation, set `allowPrivilegeEscalation: true` on that container in the ValkeyCluster's `spec.containers` first.

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.9.0
```

If the CRDs are applied after the chart upgrade, restart the operator Deployment afterwards. An operator that was running when the CRDs changed does not create per-node Services until it restarts.

The upgrade rolls every ValkeyCluster once, one node at a time.

The operator now requires `--default-valkey-image` and `--default-exporter-image`. The chart passes both from `manager.defaultImages`, set to the images v0.8 had built in. If you maintain your own operator Deployment, add both flags or the operator exits at startup.

`spec.users` and `spec.replicas` are deprecated in favour of `spec.acl.users` and `spec.replicasPerShard`. They still work, and a ValkeyCluster that uses one reports a `ConfigurationWarning` condition. Move a cluster to the new fields only after this upgrade, once the new CRDs are applied and the v0.8 operator pod is gone: a v0.8 operator reads 0 replicas from a cluster that only sets `replicasPerShard` and deletes its replicas. See the [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.9.0) for details.

## From 0.7.x to 0.8.0

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.
The v0.8 operator copies the new `podMetadata` and `serviceAccountName` fields from each ValkeyCluster to its ValkeyNodes. The v0.7 ValkeyNode CRD does not have them, so the API server drops them: the cluster reports `Ready`, but the labels and annotations never reach the pods and the pods keep the namespace's default ServiceAccount.

Run these commands to update the CRDs before applying the upgrade. `--force-conflicts` is needed because Helm owns the CRD fields it installed:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.8.0/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.8.0/config/crd/bases/valkey.io_valkeynodes.yaml
```

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.8.0
```

The upgrade does not roll Valkey pods. A ValkeyCluster created before v0.8.0 whose name is longer than the new limit (41 characters for `workloadType: StatefulSet`) can no longer be updated. See the [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.8.0) for details.

## From 0.6.x to 0.7.0

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.
The v0.7 operator writes fields to each ValkeyNode that the v0.6.0 CRDs do not have. If the CRDs are not updated first, the operator updates the same ValkeyNode on every reconcile and the cluster stays in `Reconciling/UpdatingNodes`.

Run these commands to update the CRDs before applying the upgrade. `--force-conflicts` is needed because Helm owns the CRD fields it installed:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.7.1/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.7.1/config/crd/bases/valkey.io_valkeynodes.yaml
```

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.7.0
```

The upgrade rolls every ValkeyCluster once, one node at a time, and `cluster-node-timeout` moves from 2000 ms to the Valkey default of 15000 ms unless it is set in `spec.config`. See the [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.7.0) for details.

## From 0.5.x to 0.6.0

There are breaking changes in `ValkeyCluster` migrating from `spec.networking.tls.certificate` to `spec.networking.tls.certificates.server`. See the [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.6.0) for steps on how to mitigate them.

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.

Run these commands to update the CRDs before applying the upgrade:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.6.0/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.6.0/config/crd/bases/valkey.io_valkeynodes.yaml
```

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.6.0
```

## From 0.4.x to 0.5.0

There are breaking changes in `ValkeyCluster` migrating from `spec.tls` to `spec.networking.tls`. See the [release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.5.0) for steps on how to mitigate them.

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.

Run these commands to update the CRDs before applying the upgrade:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.5.0/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.5.0/config/crd/bases/valkey.io_valkeynodes.yaml
```

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.5.0
```

## From 0.3.x to 0.4.0

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.

Run these commands to update the CRDs before applying the upgrade:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.4.0/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.4.0/config/crd/bases/valkey.io_valkeynodes.yaml
```

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.4.0
```

## From 0.2.x to 0.3.0

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.

Run these commands to update the CRDs before applying the upgrade:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.3.0/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.3.0/config/crd/bases/valkey.io_valkeynodes.yaml
```

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.3.0
```

## From 0.1.x to 0.2.0

This version updates the CRDs to match the valkey-operator release bundled in this chart.
Helm does not upgrade CRDs during `helm upgrade`, so you must apply them manually before upgrading.

Run these commands to update the CRDs before applying the upgrade:

```console
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.2.0/config/crd/bases/valkey.io_valkeyclusters.yaml
kubectl apply --server-side --force-conflicts -f https://raw.githubusercontent.com/valkey-io/valkey-operator/v0.2.0/config/crd/bases/valkey.io_valkeynodes.yaml
```

Then upgrade the chart:

```console
helm upgrade <release-name> valkey/valkey-operator --version 0.2.0
```
