# Upgrading the valkey-resources chart

## From 0.7.x

### ValkeyCluster API v1beta1

**What changed:** the chart's `appVersion` is operator v1.0.0, and it renders the ValkeyCluster as `valkey.io/v1beta1` in place of `valkey.io/v1alpha1`. The two versions have the same schema, so `cluster.spec` values need no change.

**Who is affected:** every release. Upgrade the `valkey-operator` chart to 1.0.0 first, as its [UPGRADE.md](../valkey-operator/UPGRADE.md) describes. Its CRDs serve `v1beta1`. The 0.10.x CRDs do not, and the upgrade fails with `no matches for kind "ValkeyCluster" in version "valkey.io/v1beta1"` and changes nothing.

The new `apiVersion` does not replace the ValkeyCluster or roll its pods. `helm rollback` to 0.7.x renders `v1alpha1` again, which the 1.0 CRD still serves.

### Images in the ValkeyCluster

**What changed:** the chart now renders `spec.image` and `spec.exporter.image` from `cluster.image` and `cluster.exporter.image`. Before, both were empty and the operator used its default images.

**Who is affected:**

- With the valkey-operator chart's default images (`valkey/valkey:9.0.0` and `oliver006/redis_exporter:v1.88.0`), nothing rolls. The chart defaults produce the same strings.
- With other operator default images, the new `spec.image` differs from what the pods run, and the pods roll. Before upgrading, set `cluster.image` and `cluster.exporter.image` to the images the cluster runs now.
- Releases upgraded with `helm upgrade --reuse-values` keep the old behaviour: `cluster.image` is absent, so no `spec.image` is rendered. The chart defaults are absent too, so to opt in, set `repository` and `tag` (or `sha`) for both `cluster.image` and `cluster.exporter.image`:

  ```yaml
  cluster:
    image:
      repository: valkey/valkey
      tag: "9.0.0"
    exporter:
      image:
        repository: oliver006/redis_exporter
        tag: v1.88.0
  ```

- Releases where valkey-resources is a subchart of a parent that already sets `global.imageRegistry`. The parent's value now reaches this chart, so on upgrade `spec.image` becomes `<mirror>/valkey/valkey:9.0.0` and the pods roll. The roll stalls if the mirror lacks the image. The valkey-operator chart does not apply `global.imageRegistry` to its `manager.defaultImages`, so the pods ran the unprefixed images until now. To keep them, set `cluster.spec.image` and `cluster.spec.exporter.image` to the current image strings under the subchart's key. `global.imageRegistry` does not change these:

  ```yaml
  cluster:
    spec:
      image: valkey/valkey:9.0.0
      exporter:
        image: oliver006/redis_exporter:v1.88.0
  ```

**How to configure:**

```yaml
cluster:
  image:
    repository: valkey/valkey
    tag: "8.1.0"
  exporter:
    image:
      tag: v1.80.0
```

### Empty image strings in the escape hatch

**What changed:** `cluster.additionalSpec` and `cluster.additionalSpecString` still win on conflict, but an empty string for `image` or `exporter.image` now counts as unset, and `cluster.image` or `cluster.exporter.image` applies.

**Who is affected:** values that set `image: ""` in the escape hatch to clear the image. To let the operator pick the image again, set `cluster.image: null` for Valkey or `cluster.exporter.image: null` for the exporter.

### `global.imagePullSecrets`

**What changed:** the chart appends the Secrets in `global.imagePullSecrets` to `spec.imagePullSecrets`.

**Who is affected:** releases where valkey-resources is a subchart of a parent that already sets `global.imagePullSecrets`. The parent's value now reaches this chart, the Secrets are appended to the pods' `imagePullSecrets`, and the pods roll on upgrade.

**How to configure:** there is no per-chart opt-out. Plan the upgrade for the roll, or remove `global.imagePullSecrets` from the parent, which removes it from every subchart.

`global.imagePullSecrets` takes Secret names only, as in the valkey and valkey-operator charts. A parent that sets `{name: x}` entries now fails schema validation on upgrade, before anything rolls. Change those entries to names, such as `[regcred]`, before upgrading.

## From 0.6.x

### Operator v0.10.0 and user Secrets

**What changed:** the chart's `appVersion` is operator v0.10.0. Upgrade the `valkey-operator` chart to 0.10.0 and apply both v0.10.0 CRDs first, as its [UPGRADE.md](../valkey-operator/UPGRADE.md) describes. Operator v0.10.0 no longer reads a user's password from `<cluster>-users` by default: every enabled user whose password type is `Secret` must name its Secret, and the API server rejects a new or changed user without one. With `usersSecret.create: true`, the chart now sets `password.secret.name` to its Secret on each such `cluster.spec.acl.users` entry, and checks their keys against `usersSecret.passwords`.

**Who is affected:**

- Releases with `usersSecret.create: true` and `cluster.spec.acl.users`. With the default `usersSecret.name`, the chart adds `password.secret.name: <fullname>-users`, the Secret the operator already read, so the generated ACL does not change. With a custom `usersSecret.name`, 0.6.0 left these users reading `<fullname>-users`, which the chart did not create, and 0.7.0 points them at `usersSecret.name` instead. To keep reading `<fullname>-users`, set `password.secret.name` to it on those users before upgrading. The render fails if one of those users reads a key that `usersSecret.passwords` does not have.
- Releases whose `cluster.spec.acl.users` relied on a `<fullname>-users` Secret created outside the chart. Add `password.secret.name` to each such user.
- Releases with the deprecated `cluster.spec.users` that relied on the default Secret. Operator v0.10.0 rejects any change to a stored `users` list, so the chart cannot add the name. The cluster reports `Degraded` with reason `UsersACLUnresolved` until you move the users to `cluster.spec.acl.users`, with `password.secret.name` set, in the same upgrade that removes `cluster.spec.users`.

**How to configure:** list the clusters to fix with the check in the [v0.10.0 release notes](https://github.com/valkey-io/valkey-operator/releases/tag/v0.10.0), which also covers `spec.config` keys the new rules reject.

### Validated `cluster.spec`

**What changed:** `cluster.spec` was a pass-through to `ValkeyCluster.spec`. It is now validated by `values.schema.json`, which follows the ValkeyCluster CRD at the chart's `appVersion` (v0.10.0). The schema rejects keys the CRD does not have, so `helm install`, `helm upgrade`, `helm lint` and `helm template` fail on them. Kubernetes types embedded in the spec (`resources`, `affinity`, `tolerations`, `topologySpreadConstraints`, `containers`, `config` and similar) stay open. Every field accepts `null`. `cluster` itself accepts only `annotations`, `labels`, `spec`, `additionalSpec` and `additionalSpecString`.

**Who is affected:**

- Values that use only v0.9.0 fields are not affected. Apart from the user Secret change above, they render byte-identical to 0.6.0.
- Values with a CRD field newer than the chart. These used to pass through.
- Values with a typo at a level the operator owns. The API server used to prune the unknown key without a message.
- Values with a templated string on a field the schema types as integer, boolean or enum, such as `shards: "{{ .Values.extraValues.shards }}"`. Validation runs before `tpl`, so the schema sees the string.
- Releases upgraded with `helm upgrade --reuse-values`. Helm replaces the chart defaults with the values of the previous release, so `cluster.additionalSpec` is absent and the chart treats it as empty. Reused 0.6.0 values that use only v0.9.0 fields render unchanged. Helm also carries every key of the previous release into the new schema, so an unknown key from an earlier release fails the upgrade even when your values file no longer sets it. Run `helm get values <release>`, remove or move the key, and pass the result with `-f` (or use `--reset-then-reuse-values` with `--set` overrides).

**How to configure:** fix a typo in place. Move a field newer than the chart to `cluster.additionalSpec`:

```yaml
cluster:
  spec:
    shards: 3
  additionalSpec:
    someNewField: value
```

`additionalSpec` is deep-merged over `cluster.spec`. Maps merge, lists replace, and the escape hatch wins on conflict, including `false`, `0`, `""` and `[]`. A `null` deletes the key. The chart's own logic (the `replicasPerShard` default, `serviceAccountName`, the `usersSecret` checks) runs on the merged result.

To template a typed field, set it in `cluster.additionalSpecString`. It is rendered with `tpl` and parsed as YAML before the merge, so the result keeps its type:

```yaml
cluster:
  additionalSpecString: |
    shards: {{ .Values.extraValues.shards }}
```

The rendered spec then passes through `tpl` a second time with the rest of the spec, so a literal `{{` in `additionalSpecString` needs escaping twice.

## From 0.4.x

### Objects named after the release

**What changed:** the ValkeyCluster and the other objects the chart renders are named `<release>` instead of `<release>-valkey-resources`. The operator already prefixes what it creates with `valkey-`, so a release `cache` now gives the headless Service `valkey-cache` instead of `valkey-cache-valkey-resources`.

**Who is affected:** releases that do not set `fullnameOverride` and whose release name does not contain `valkey-resources` (or the `nameOverride` value, which 0.4.x used in place of the suffix). Aliased subchart copies keep their 0.4.x names and are not affected.

**How to configure:** before upgrading, set `fullnameOverride` to the current ValkeyCluster name to keep the cluster. Read it with `kubectl get valkeycluster -n <namespace>`; with default values it is `<release>-valkey-resources`:

```yaml
fullnameOverride: <release>-valkey-resources
```

Without it, the upgrade replaces the ValkeyCluster with a new, empty one under the new name and the old cluster's pods stop. With persistence and the default `reclaimPolicy: Retain`, the old PersistentVolumeClaims stay behind, but the new cluster does not use them. With `cluster.spec.persistence.reclaimPolicy: Delete`, removing the old ValkeyCluster also deletes its PersistentVolumeClaims, and the volumes behind them unless their StorageClass retains them: the data is gone. Check the policy, and take a backup, before upgrading a release without `fullnameOverride`. To move to the shorter name, create a new release and migrate the data to it.
