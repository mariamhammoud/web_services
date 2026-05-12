{{- define "wordpress.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- printf "%s" $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "wordpress.labels" -}}
app.kubernetes.io/name: {{ include "wordpress.fullname" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
environment: {{ .Values.env.environment | default "dev" }}
{{- end -}}

{{- define "wordpress.configChecksum" -}}
{{- printf "%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n" .Values.wordpress.dbHost .Values.wordpress.dbName .Values.wordpress.dbUser .Values.wordpress.dbTablePrefix .Values.wordpress.debug .Values.wordpress.home .Values.wordpress.siteUrl .Values.wordpress.autoInstall .Values.wordpress.installTitle .Values.wordpress.installAdminUser .Values.wordpress.installAdminEmail | sha256sum -}}
{{- end -}}

{{- define "wordpress.secretChecksum" -}}
{{- printf "%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n" .Values.wordpress.dbPassword .Values.wordpress.installAdminPassword .Values.wordpress.authKey .Values.wordpress.secureAuthKey .Values.wordpress.loggedInKey .Values.wordpress.nonceKey .Values.wordpress.authSalt .Values.wordpress.secureAuthSalt .Values.wordpress.loggedInSalt .Values.wordpress.nonceSalt | sha256sum -}}
{{- end -}}
