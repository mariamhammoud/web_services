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

{{- define "wordpress.mariadb.fullname" -}}
{{- printf "%s-mariadb" (include "wordpress.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "wordpress.dbHost" -}}
{{- if .Values.wordpress.dbHost -}}
{{- .Values.wordpress.dbHost -}}
{{- else if .Values.mariadb.enabled -}}
{{- printf "%s-0.%s:%v" (include "wordpress.mariadb.fullname" .) (include "wordpress.mariadb.fullname" .) .Values.mariadb.service.port -}}
{{- end -}}
{{- end -}}

{{- define "wordpress.configChecksum" -}}
{{- printf "%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n" (include "wordpress.dbHost" .) .Values.wordpress.dbName .Values.wordpress.dbUser .Values.wordpress.dbTablePrefix .Values.wordpress.debug .Values.wordpress.home .Values.wordpress.siteUrl .Values.wordpress.autoInstall .Values.wordpress.installTitle .Values.wordpress.installAdminUser .Values.wordpress.installAdminEmail | sha256sum -}}
{{- end -}}

{{- define "wordpress.secretChecksum" -}}
{{- printf "%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n" .Values.wordpress.dbPassword .Values.wordpress.installAdminPassword .Values.wordpress.authKey .Values.wordpress.secureAuthKey .Values.wordpress.loggedInKey .Values.wordpress.nonceKey .Values.wordpress.authSalt .Values.wordpress.secureAuthSalt .Values.wordpress.loggedInSalt .Values.wordpress.nonceSalt | sha256sum -}}
{{- end -}}

{{- define "wordpress.mariadbSecretChecksum" -}}
{{- printf "%s\n%s\n" (default .Values.wordpress.dbPassword .Values.mariadb.rootPassword) (default .Values.wordpress.dbPassword .Values.mariadb.password) | sha256sum -}}
{{- end -}}
