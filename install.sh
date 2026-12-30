#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

VERSION="$(cat VERSION)"
SETTINGS_FILE="${SETTINGS_FILE:-settings.env}"
APIS="artifactregistry.googleapis.com cloudbuild.googleapis.com cloudresourcemanager.googleapis.com firestore.googleapis.com iam.googleapis.com run.googleapis.com"
PERMISSIONS="cloudbuild.builds.create datastore.databases.create datastore.entities.create iam.serviceAccounts.actAs iam.serviceAccounts.create resourcemanager.projects.setIamPolicy run.services.create run.services.setIamPolicy serviceusage.services.enable serviceusage.services.use"

usage() {
  cat <<EOF
Usage: ./install.sh COMMAND [TERRAFORM OPTIONS]

  check     Check the tools, login, permissions and settings
  plan      Show what would change, without changing anything
  apply     Install or upgrade the application
  verify    Check that the installed application works
  destroy   Remove the application and its database

Settings are read from settings.env. Use SETTINGS_FILE to choose another file.
EOF
}

info() { echo "==> $*"; }

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

load_settings() {
  [[ -f "$SETTINGS_FILE" ]] || fail "$SETTINGS_FILE not found. Copy settings.env.example to settings.env and fill it in."
  set -a
  source "$SETTINGS_FILE"
  set +a

  local name
  for name in PROJECT_ID REGION ARTIFACT_REGISTRY STATE_BUCKET; do
    [[ -n "${!name:-}" ]] || fail "$name is missing in $SETTINGS_FILE"
  done
  [[ "$ARTIFACT_REGISTRY" =~ ^([a-z0-9-]+)-docker\.pkg\.dev/([^/]+)/([^/]+)$ ]] ||
    fail "ARTIFACT_REGISTRY must look like REGION-docker.pkg.dev/PROJECT/REPOSITORY"
  REGISTRY_LOCATION="${BASH_REMATCH[1]}"
  REGISTRY_PROJECT="${BASH_REMATCH[2]}"
  REGISTRY_REPOSITORY="${BASH_REMATCH[3]}"
  STATE_BUCKET="${STATE_BUCKET#gs://}"
  FIRESTORE_DATABASE="${FIRESTORE_DATABASE:-(default)}"
  [[ "$FIRESTORE_DATABASE" != "default" ]] ||
    fail "Leave FIRESTORE_DATABASE empty to use the (default) database"

  export CLOUDSDK_CORE_PROJECT="$PROJECT_ID"
  export CLOUDSDK_CORE_DISABLE_PROMPTS=1
  export TF_VAR_project_id="$PROJECT_ID"
  export TF_VAR_region="$REGION"
  export TF_VAR_firestore_database="$FIRESTORE_DATABASE"
  export TF_VAR_frontend_image="$ARTIFACT_REGISTRY/hello-world-frontend:$VERSION"
  export TF_VAR_backend_image="$ARTIFACT_REGISTRY/hello-world-backend:$VERSION"
}

login() {
  local tool
  for tool in gcloud terraform curl; do
    command -v "$tool" >/dev/null || fail "$tool is not installed"
  done
  GOOGLE_OAUTH_ACCESS_TOKEN="$(gcloud auth print-access-token)" || fail "Not logged in. Run: gcloud auth login"
  export GOOGLE_OAUTH_ACCESS_TOKEN
}

check_permissions() {
  local permission body="" granted missing=""
  for permission in $PERMISSIONS; do
    body="$body${body:+,}\"$permission\""
  done
  granted="$(curl -sS --fail -X POST -H @- -H "Content-Type: application/json" \
    -d "{\"permissions\":[$body]}" \
    "https://cloudresourcemanager.googleapis.com/v1/projects/$PROJECT_ID:testIamPermissions" \
    <<<"Authorization: Bearer $GOOGLE_OAUTH_ACCESS_TOKEN")" ||
    fail "Cannot read project $PROJECT_ID. Check the project ID and your access."
  for permission in $PERMISSIONS; do
    [[ "$granted" == *"\"$permission\""* ]] || missing="$missing $permission"
  done
  [[ -z "$missing" ]] || fail "Your account is missing these permissions on $PROJECT_ID:$missing"
}

check() {
  info "Account:  $(gcloud config get-value account 2>/dev/null)"
  info "Project:  $PROJECT_ID"
  info "Region:   $REGION"
  info "Registry: $ARTIFACT_REGISTRY"
  info "Database: $FIRESTORE_DATABASE"
  info "State:    gs://$STATE_BUCKET/hello-world/state"
  info "Version:  $VERSION"

  check_permissions
  gcloud storage buckets describe "gs://$STATE_BUCKET" --format="value(name)" >/dev/null ||
    fail "Cannot read the state bucket gs://$STATE_BUCKET"

  local format
  format="$(gcloud artifacts repositories describe "$REGISTRY_REPOSITORY" \
    --project="$REGISTRY_PROJECT" --location="$REGISTRY_LOCATION" --format="value(format)")" ||
    fail "Cannot read the registry $ARTIFACT_REGISTRY"
  [[ "$format" == "DOCKER" ]] || fail "$ARTIFACT_REGISTRY is a $format repository. It must be a Docker repository."
  info "All checks passed"
}

enable_apis() {
  local api enabled missing=""
  enabled="$(gcloud services list --enabled --format="value(config.name)")"
  for api in $APIS; do
    grep -qxF "$api" <<<"$enabled" || missing="$missing $api"
  done
  if [[ -z "$missing" ]]; then
    info "The Google Cloud APIs are already on"
    return
  fi
  info "Turning on the Google Cloud APIs:$missing"
  gcloud services enable $missing
  info "Waiting 2 minutes for the new APIs and their permissions to be ready"
  sleep "${API_WAIT:-120}"
}

image_exists() {
  local tags
  tags="$(gcloud artifacts docker tags list "$ARTIFACT_REGISTRY/$1" --format="value(tag.basename())" 2>/dev/null)" || return 1
  grep -qxF "$VERSION" <<<"$tags"
}

build_images() {
  if image_exists hello-world-frontend && image_exists hello-world-backend; then
    info "Images for version $VERSION are already in the registry"
    return
  fi
  info "Building the images with Cloud Build"
  local options=()
  if [[ -n "${BUILD_SERVICE_ACCOUNT:-}" ]]; then
    options+=("--service-account=projects/$PROJECT_ID/serviceAccounts/$BUILD_SERVICE_ACCOUNT")
  fi
  gcloud builds submit . \
    --config=cloudbuild.yaml \
    --region="$REGION" \
    --gcs-source-staging-dir="gs://$STATE_BUCKET/hello-world/source" \
    --substitutions="_REGISTRY=$ARTIFACT_REGISTRY,_VERSION=$VERSION" \
    ${options[@]+"${options[@]}"}
}

terraform_init() {
  terraform -chdir=terraform init -reconfigure -input=false \
    -backend-config="bucket=$STATE_BUCKET" \
    -backend-config="prefix=hello-world/state" >/dev/null
}

verify() {
  local frontend backend response="" status attempt
  frontend="$(terraform -chdir=terraform output -raw frontend_url 2>/dev/null)" || fail "The application is not installed"
  backend="$(terraform -chdir=terraform output -raw backend_url)"

  info "Checking the front end: $frontend"
  for attempt in {1..12}; do
    response="$(curl -sS --fail --max-time 20 "$frontend/api/message" 2>/dev/null)" && break
    response=""
    echo "    Not ready yet, trying again ($attempt of 12)"
    sleep "${VERIFY_WAIT:-10}"
  done
  [[ "$response" == *'"message"'* ]] || fail "The front end did not return the message. See Troubleshooting in README.md."
  curl -sS --fail --max-time 20 -o /dev/null "$frontend/" || fail "The home page did not load"
  info "Message from the database: $response"

  info "Checking that the back end is private: $backend"
  status="$(curl -sS --max-time 20 -o /dev/null -w '%{http_code}' "$backend/api/message")" || fail "The back end did not answer"
  [[ "$status" == "403" ]] || fail "The back end returned $status without credentials. Expected 403."
  info "The back end rejected a call without credentials (403)"
  info "The application works"
}

command="${1:-help}"
[[ $# -eq 0 ]] || shift

case "$command" in
  check | plan | apply | verify | destroy)
    load_settings
    login
    ;;
  help | -h | --help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac

case "$command" in
  check)
    check
    ;;
  plan)
    check
    terraform_init
    terraform -chdir=terraform plan -lock=false "$@"
    ;;
  apply)
    check
    enable_apis
    build_images
    terraform_init
    terraform -chdir=terraform apply "$@"
    info "Installed. Next step: ./install.sh verify"
    ;;
  verify)
    terraform_init
    verify
    ;;
  destroy)
    terraform_init
    terraform -chdir=terraform destroy "$@"
    info "Removed. The images, the APIs and the state bucket were left in place."
    ;;
esac
