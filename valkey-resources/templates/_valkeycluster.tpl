{{/*
Steps that build the ValkeyCluster spec. templates/valkeycluster.yaml calls
them in order on a deep copy of cluster.spec. Each step changes dict "spec" in
place and outputs nothing. Call with (dict "spec" $spec "root" $).

Order: spec.additional runs first, because every later step reads the merged
spec and must see values set through the escape hatch. The other steps read
fields no other step writes, so their order among themselves is free.
*/}}

{{/*
Merge cluster.additionalSpec, then cluster.additionalSpecString rendered
through tpl and parsed as YAML, over the spec.
*/}}
{{- define "valkey-resources.spec.additional" -}}
{{- $spec := .spec }}
{{- $root := .root }}
{{- include "valkey-resources.deepMerge" (dict "dst" $spec "src" (deepCopy ($root.Values.cluster.additionalSpec | default dict))) }}
{{- with $root.Values.cluster.additionalSpecString }}
{{- $extra := fromYaml (tpl . $root) }}
{{- if hasKey $extra "Error" }}
{{- fail (printf "cluster.additionalSpecString is not valid YAML: %s" $extra.Error) }}
{{- end }}
{{- include "valkey-resources.deepMerge" (dict "dst" $spec "src" $extra) }}
{{- end }}
{{- end }}

{{/*
Pin the Valkey and exporter images from cluster.image and
cluster.exporter.image, so an operator upgrade does not change them. An image
already set in cluster.spec or through the escape hatch wins.
*/}}
{{- define "valkey-resources.spec.images" -}}
{{- $spec := .spec }}
{{- $root := .root }}
{{- $image := $root.Values.cluster.image }}
{{- if and (kindIs "map" $image) $image (not $spec.image) }}
{{- $_ := set $spec "image" (include "valkey-resources.image" (dict "image" $image "global" $root.Values.global "path" "cluster.image")) }}
{{- end }}
{{- $exporterImage := ($root.Values.cluster.exporter | default dict).image }}
{{- if and (kindIs "map" $exporterImage) $exporterImage }}
{{- $exporter := $spec.exporter }}
{{- if not (kindIs "map" $exporter) }}
{{- $exporter = dict }}
{{- end }}
{{- if not $exporter.image }}
{{- $_ := set $exporter "image" (include "valkey-resources.image" (dict "image" $exporterImage "global" $root.Values.global "path" "cluster.exporter.image")) }}
{{- $_ := set $spec "exporter" $exporter }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Add the Secret names in global.imagePullSecrets to spec.imagePullSecrets. A
name already in the list is kept once. Names are compared after tpl, which the
final render applies to the whole spec.
*/}}
{{- define "valkey-resources.spec.pullSecrets" -}}
{{- $spec := .spec }}
{{- $root := .root }}
{{- $globalSecrets := (($root.Values.global | default dict).imagePullSecrets | default list) }}
{{- if $globalSecrets }}
{{- $secrets := list }}
{{- if kindIs "slice" $spec.imagePullSecrets }}
{{- $secrets = $spec.imagePullSecrets }}
{{- end }}
{{- $have := dict }}
{{- range $secret := $secrets }}
{{- if kindIs "map" $secret }}
{{- $_ := set $have (tpl (toString $secret.name) $root) true }}
{{- end }}
{{- end }}
{{- range $secret := $globalSecrets }}
{{- $name := tpl (toString $secret) $root }}
{{- if not (hasKey $have $name) }}
{{- $secrets = append $secrets (dict "name" $secret) }}
{{- $_ := set $have $name true }}
{{- end }}
{{- end }}
{{- $_ := set $spec "imagePullSecrets" $secrets }}
{{- end }}
{{- end }}

{{/*
Apply cluster.image.pullPolicy and cluster.exporter.image.pullPolicy.
ValkeyCluster has no pull policy field, so the containers patch reaches the
operator's containers by name, compared after tpl. An imagePullPolicy already
set on the entry wins.
*/}}
{{- define "valkey-resources.spec.pullPolicies" -}}
{{- $spec := .spec }}
{{- $root := .root }}
{{- $pullPolicies := list (list "server" (($root.Values.cluster.image | default dict).pullPolicy | default "")) (list "metrics-exporter" ((($root.Values.cluster.exporter | default dict).image | default dict).pullPolicy | default "")) }}
{{- range $pair := $pullPolicies }}
{{- $containerName := index $pair 0 }}
{{- $policy := index $pair 1 }}
{{- /* A disabled exporter has no base container, so a patch entry for it would become an image-less container */}}
{{- $exporterOff := and (eq $containerName "metrics-exporter") (kindIs "map" $spec.exporter) (kindIs "bool" $spec.exporter.enabled) (not $spec.exporter.enabled) }}
{{- if and $policy (not $exporterOff) }}
{{- $containers := list }}
{{- if kindIs "slice" $spec.containers }}
{{- $containers = $spec.containers }}
{{- end }}
{{- $found := false }}
{{- range $container := $containers }}
{{- if and (kindIs "map" $container) (eq (tpl (toString $container.name) $root) $containerName) }}
{{- $found = true }}
{{- if not $container.imagePullPolicy }}
{{- $_ := set $container "imagePullPolicy" $policy }}
{{- end }}
{{- end }}
{{- end }}
{{- if not $found }}
{{- $containers = append $containers (dict "name" $containerName "imagePullPolicy" $policy) }}
{{- end }}
{{- $_ := set $spec "containers" $containers }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Treat a null replicas or replicasPerShard as unset, which drops a value reused
from an earlier release. Without either field the operator runs no replicas,
so default replicasPerShard to 1.
*/}}
{{- define "valkey-resources.spec.replicas" -}}
{{- $spec := .spec }}
{{- range $field := list "replicas" "replicasPerShard" }}
{{- if and (hasKey $spec $field) (kindIs "invalid" (get $spec $field)) }}
{{- $_ := unset $spec $field }}
{{- end }}
{{- end }}
{{- if not (or (hasKey $spec "replicas") (hasKey $spec "replicasPerShard")) }}
{{- $_ := set $spec "replicasPerShard" 1 }}
{{- end }}
{{- end }}

{{/*
Point spec.serviceAccountName at the chart's ServiceAccount when
serviceAccount.create or serviceAccount.name is set. An explicit
serviceAccountName wins, but with serviceAccount.create it must match.
*/}}
{{- define "valkey-resources.spec.serviceAccount" -}}
{{- $spec := .spec }}
{{- $root := .root }}
{{- $sa := $root.Values.serviceAccount }}
{{- /* Render the chart's name only where it is used: serviceAccount.name can hold a template that fails when unused */}}
{{- if and (or $sa.create $sa.name) (not (hasKey $spec "serviceAccountName")) }}
{{- $_ := set $spec "serviceAccountName" (include "valkey-resources.serviceAccountName" $root) }}
{{- else if $sa.create }}
{{- $chartName := include "valkey-resources.serviceAccountName" $root }}
{{- $specName := tpl (toString $spec.serviceAccountName) $root }}
{{- if ne $specName $chartName }}
{{- fail (printf "cluster.spec.serviceAccountName is %q, so the ServiceAccount %q that serviceAccount.create renders would go unused: remove one of them, or set serviceAccount.name to match" $specName $chartName) }}
{{- end }}
{{- end }}
{{- end }}

{{/*
With usersSecret.create, point the users that read a password from a Secret
at the chart's users Secret, and check that it holds a password for each user
that reads it. Covers acl.users and the deprecated users. Operator v0.10.0 no
longer defaults a user's Secret, so acl.users entries get the name set.
*/}}
{{- define "valkey-resources.spec.usersSecret" -}}
{{- $spec := .spec }}
{{- $root := .root }}
{{- if $root.Values.usersSecret.create }}
{{- $secretName := include "valkey-resources.usersSecretName" $root }}
{{- $users := list }}
{{- range $user := ($spec.users | default list) }}
{{- $user = deepCopy $user }}
{{- /* The operator reads no password for these users */}}
{{- if not (or $user.nopass $user.resetpass (and (kindIs "bool" $user.enabled) (not $user.enabled))) }}
{{- $ref := deepCopy (default dict $user.passwordSecret) }}
{{- $refName := tpl (toString (default "" $ref.name)) $root }}
{{- if or (eq $refName "") (eq $refName $secretName) }}
{{- if and $root.Values.usersSecret.name (eq $refName "") }}
{{- $_ := set $ref "name" $secretName }}
{{- $_ := set $user "passwordSecret" $ref }}
{{- end }}
{{- $userName := tpl (toString $user.name) $root }}
{{- range $key := (default (list $userName) $ref.keys) }}
{{- $key = tpl (toString $key) $root }}
{{- if not (hasKey $root.Values.usersSecret.passwords $key) }}
{{- fail (printf "cluster.spec.users %q reads password key %q, but usersSecret.passwords has no entry for it" $userName $key) }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
{{- $users = append $users $user }}
{{- end }}
{{- if $spec.users }}
{{- $_ := set $spec "users" $users }}
{{- end }}
{{- if $spec.acl }}
{{- if $spec.acl.users }}
{{- $aclUsers := list }}
{{- range $user := $spec.acl.users }}
{{- $user = deepCopy $user }}
{{- $password := deepCopy (default dict $user.password) }}
{{- $state := tpl (toString (default "Enabled" $user.state)) $root }}
{{- $type := tpl (toString (default "Secret" $password.type)) $root }}
{{- /* The operator reads no password for these users */}}
{{- if and (ne $state "Disabled") (eq $type "Secret") }}
{{- $ref := deepCopy (default dict $password.secret) }}
{{- $refName := tpl (toString (default "" $ref.name)) $root }}
{{- if or (eq $refName "") (eq $refName $secretName) }}
{{- if eq $refName "" }}
{{- $_ := set $ref "name" $secretName }}
{{- $_ := set $password "secret" $ref }}
{{- $_ := set $user "password" $password }}
{{- end }}
{{- $userName := tpl (toString $user.name) $root }}
{{- range $key := (default (list $userName) $ref.keys) }}
{{- $key = tpl (toString $key) $root }}
{{- if not (hasKey $root.Values.usersSecret.passwords $key) }}
{{- fail (printf "cluster.spec.acl.users %q reads password key %q, but usersSecret.passwords has no entry for it" $userName $key) }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
{{- $aclUsers = append $aclUsers $user }}
{{- end }}
{{- $_ := set $spec.acl "users" $aclUsers }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
