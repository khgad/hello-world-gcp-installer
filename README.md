# Hello world application

A small web application, with an installer that deploys it into your own Google Cloud project.

```text
Browser -> Front end (public) -> Back end (private) -> Firestore
```

| Part | Technology |
|---|---|
| Front end | HTML and JavaScript, served by Node.js on Cloud Run |
| Back end | Python and FastAPI on Cloud Run |
| Database | Firestore, document `messages/hello`, field `text` |

The front end calls the back end with an identity token for its own service account. Cloud Run
rejects every other caller. The back end can only read its own database.

## Install

Use a Linux or macOS machine with `gcloud`, `curl` and Terraform 1.9 or later.
Docker is not needed.

### 1. Create a registry and a bucket

Skip this step if you already have a Docker repository in Artifact Registry and a bucket for the
Terraform state.

```bash
gcloud services enable artifactregistry.googleapis.com --project=PROJECT_ID
gcloud artifacts repositories create REPOSITORY --project=PROJECT_ID --location=REGION --repository-format=docker
gcloud storage buckets create gs://BUCKET_NAME --project=PROJECT_ID --location=REGION --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets update gs://BUCKET_NAME --versioning
```

### 2. Fill in the settings

```bash
cp settings.env.example settings.env
```

| Setting | Required | Meaning |
|---|---|---|
| `PROJECT_ID` | Yes | Project to install in |
| `REGION` | Yes | Region for Cloud Run, Firestore and Cloud Build |
| `ARTIFACT_REGISTRY` | Yes | `REGION-docker.pkg.dev/PROJECT/REPOSITORY` |
| `STATE_BUCKET` | Yes | Bucket for the Terraform state and the build source |
| `FIRESTORE_DATABASE` | No | Name of the database to create. Empty uses `(default)`. |
| `BUILD_SERVICE_ACCOUNT` | No | Email of the Cloud Build service account. Empty uses the project default. |

### 3. Run the installer

```bash
gcloud auth login
./install.sh check
./install.sh plan
./install.sh apply
./install.sh verify
```

| Command | What it does |
|---|---|
| `check` | Checks the tools, login, permissions and settings |
| `plan` | Shows what would change, without changing anything |
| `apply` | Turns on the missing APIs, tests and builds the images, then runs Terraform, which asks before it creates anything |
| `verify` | Checks that the page returns the message and that the back end rejects a call without credentials |
| `destroy` | Removes the application **and its database**. Keeps the images, APIs, registry and bucket. |

`apply` prints the address of the application. It is safe to run again if it stops halfway.

**To upgrade,** get the new version, keep your `settings.env`, and run the same commands. `VERSION`
sets the image tag, and an existing tag is not built again. If you change the application code,
change `VERSION` too.

## Use your own Terraform or pipeline

`terraform/modules/hello-world` contains only the application's resources. Call it from your own
code, with your own provider and state:

```hcl
module "hello_world" {
  source = "git::https://YOUR_GIT_HOST/YOUR_REPOSITORY.git//terraform/modules/hello-world?ref=v1.0.0"

  project_id     = "my-project"
  region         = "europe-west1"
  frontend_image = "europe-west1-docker.pkg.dev/my-project/my-repo/hello-world-frontend:1.0.0"
  backend_image  = "europe-west1-docker.pkg.dev/my-project/my-repo/hello-world-backend:1.0.0"
}
```

Optional inputs are `name`, `firestore_database` and `labels`. The `run`, `firestore`, `iam` and
`cloudresourcemanager` APIs must be on.

Build the images first. Use `cloudbuild.yaml` in your own trigger with the `_REGISTRY` and `_VERSION`
substitutions, or build `frontend/` and `backend/` for `linux/amd64` in another pipeline.

## Assumptions

- **Purpose.** This is a test environment, not production, and the message is not sensitive.
- **Project.** You have a project with billing, and you provide the registry and the state bucket.
- **Region.** It supports Cloud Run, Firestore and Cloud Build.
- **Public front end.** Anyone with the address can open the page, and there is no sign-in. Your
  organization policy allows this (`constraints/run.managed.requireInvokerIam` is not enforced).
- **Private back end.** Only the front end can call it. It has an internet address, protected by IAM.
- **Permissions.** The installer account can turn on APIs, create the resources and grant IAM roles.
  `./install.sh check` lists what is missing.
- **Cloud Build.** Its service account has `roles/storage.objectViewer`, `roles/logging.logWriter`
  and `roles/artifactregistry.writer`. It can reach Docker Hub, npm and PyPI.
- **Registry in another project.** The Cloud Run service agent has `roles/artifactregistry.reader`
  on it.
- **Database.** The installer creates it, so the name is not in use yet. A project has only one
  `(default)` database, and only that one gets the free quota.
- **Existing Terraform.** If you have your own, you use our module and keep your own state.

For production, consider sign-in, a load balancer with your own domain, private networking,
monitoring, backups and your own encryption keys.

## Design choices

| Choice | Reason |
|---|---|
| Cloud Run, two services | No servers to manage. Each service scales separately and has only the access it needs. |
| Firestore | No password, network or server to set up |
| Terraform with a small script | You can review every resource. The script only does what must happen before Terraform. |
| Images built in your project | You can read, test and scan everything that runs |
| Invoker check turned off on the front end | Google recommends it for public services, and it works where `allUsers` is blocked |

## Troubleshooting

| Problem | What to do |
|---|---|
| `PERMISSION_DENIED` after `apply` turned on APIs | Wait two minutes and run `apply` again |
| The build fails | Open the log link that `gcloud` prints, and check the Cloud Build roles in [Assumptions](#assumptions) |
| The page or `verify` fails just after `apply` | New IAM roles can take about 5 minutes to work. Try again, then read the back end logs. |
| The database already exists | Set `FIRESTORE_DATABASE` to a new name |
| `apply` fails soon after `destroy` | Firestore blocks a deleted database name for 5 minutes |

```bash
gcloud run services logs read hello-world-backend --project=PROJECT_ID --region=REGION
```

## Build the installer package

The package is a tagged version of this repository. The images are built in your project during the
installation. To release a version, set the number in `VERSION`, commit, and create the tag:

```bash
git tag "v$(cat VERSION)"
```

For a customer who cannot reach the repository, create a zip file from the tag:

```bash
git archive --format=zip --prefix="hello-world-$(cat VERSION)/" -o "hello-world-$(cat VERSION).zip" "v$(cat VERSION)"
```

## Run it locally

You need Docker with Docker Compose, but no Google Cloud account.

```bash
docker compose up --build
```

Open http://localhost:8080. To change the message, run this and reload the page:

```bash
docker compose run --rm seed python /local/seed.py "Hello again"
```

Run the tests:

```bash
docker build --target test -t hello-frontend-test frontend && docker run --rm hello-frontend-test
docker build --target test -t hello-backend-test backend && docker run --rm hello-backend-test
(cd terraform/modules/hello-world && terraform init && terraform test)
```

Local runs do not check IAM. `./install.sh verify` checks it on a real installation.
