{{/*
Expand the name of the chart.
*/}}
{{- define "kali-sshd.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "kali-sshd.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Chart name and version as the helm.sh/chart label.
*/}}
{{- define "kali-sshd.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels.
*/}}
{{- define "kali-sshd.labels" -}}
helm.sh/chart: {{ include "kali-sshd.chart" . }}
{{ include "kali-sshd.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels. These must not change between upgrades.
*/}}
{{- define "kali-sshd.selectorLabels" -}}
app.kubernetes.io/name: {{ include "kali-sshd.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Name of the secret that holds the root password.
*/}}
{{- define "kali-sshd.secretName" -}}
{{- if .Values.auth.existingSecret }}
{{- .Values.auth.existingSecret }}
{{- else }}
{{- include "kali-sshd.fullname" . }}
{{- end }}
{{- end }}

{{/*
Root password of the chart-owned secret.

Resolution order:

  1. auth.password, when the user set it;
  2. the password already stored in the chart-owned secret, so helm upgrade
     does not rotate the password behind the user's back;
  3. a freshly generated one.

The result is cached in the values map so that every template rendered for the
same release sees the same string. That is what lets NOTES.txt print exactly
the password that is written into the Secret. lookup returns nothing outside a
cluster, so plain helm template/--dry-run renders a new password every time.
*/}}
{{- define "kali-sshd.rootPassword" -}}
{{- if .Values.auth.password -}}
{{- .Values.auth.password -}}
{{- else -}}
{{- $cached := index .Values.auth "__generatedPassword" | default "" -}}
{{- if $cached -}}
{{- $cached -}}
{{- else -}}
{{- $password := randAlphaNum 24 -}}
{{- $existing := lookup "v1" "Secret" .Release.Namespace (include "kali-sshd.fullname" .) -}}
{{- if $existing -}}
{{- $data := default dict $existing.data -}}
{{- if hasKey $data .Values.auth.secretKey -}}
{{- $password = index $data .Values.auth.secretKey | b64dec -}}
{{- end -}}
{{- end -}}
{{- $_ := set .Values.auth "__generatedPassword" $password -}}
{{- $password -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
True when root SSH keys are configured, inline or through an existing secret.
Whitespace-only input does not count.
*/}}
{{- define "kali-sshd.hasAuthorizedKeys" -}}
{{- if or (trim .Values.auth.authorizedKeys) .Values.auth.existingAuthorizedKeysSecret -}}
true
{{- end -}}
{{- end }}

{{/*
Name of the ConfigMap that carries authorized_keys.
*/}}
{{- define "kali-sshd.authorizedKeysConfigMapName" -}}
{{- printf "%s-authorized-keys" (include "kali-sshd.fullname" .) -}}
{{- end }}

{{/*
Name of the ConfigMap that carries the sshd drop-in.
*/}}
{{- define "kali-sshd.sshdConfigMapName" -}}
{{- printf "%s-sshd-config" (include "kali-sshd.fullname" .) -}}
{{- end }}

{{/*
True when password authentication must be turned off. A key has to exist first,
otherwise the switch would lock everybody out.
*/}}
{{- define "kali-sshd.passwordAuthDisabled" -}}
{{- if .Values.auth.disablePasswordAuthentication -}}
{{- if include "kali-sshd.hasAuthorizedKeys" . -}}
true
{{- end -}}
{{- end -}}
{{- end }}
