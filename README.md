# Jenkins PERN Deployment Pipeline

Course project 208 from the Ondia AWS and DevOps archive. Jenkins checks out the pinned [Project 207](https://github.com/iam-oluchukwu/207-ansible-pern-deployment) implementation, builds the three images, and tests Todo CRUD through the web proxy. With deployment enabled, it tags those images, publishes them to private Amazon ECR repositories, and deploys them to three EC2 instances with Ansible.

## Run the CI build

1. Set up a Jenkins Pipeline job that loads `Jenkinsfile` from this repository. Use a dedicated Linux x86-64 agent labeled `docker-aws`, with Git, Docker with the Compose plugin, and Python 3. Reserve local port 3000 for the integration test.
2. Run the initial build with `DEPLOY` unchecked. Check the console for `Todo API CRUD smoke test passed`. Compose removes its temporary containers and volume when this stage exits.

## Enable the AWS deployment

1. Run `terraform init`, review the plan, and apply the configuration in `terraform/`. Supply an AWS region, existing VPC ID, public subnet ID, existing EC2 key pair name, Jenkins agent's trusted SSH source CIDR and the trusted client CIDR for port 3000. The configuration creates the workers and ECR repositories. Use an existing Jenkins installation or run Jenkins on a dedicated EC2 instance.
2. Install AWS CLI, Ansible, boto3 and botocore on the Jenkins agent. Give the agent an AWS role with EC2 discovery access and ECR authorization, push and pull permissions scoped to the three ECR repositories where applicable.
3. Add these Jenkins credentials. Obtain and verify the host keys for all three worker instances before adding them to the known_hosts file.

| Credential ID | Jenkins credential type | Contents |
| --- | --- | --- |
| `pern-ec2-ssh` | SSH username with private key | `ec2-user` and the EC2 key |
| `pern-known-hosts` | Secret file | Verified SSH host keys for the IP addresses used by inventory |
| `pern-vault-password` | Secret file | Password for the encrypted Ansible variables |
| `pern-vault-vars` | Secret file | Ansible Vault YAML with a `pern_db_password` variable |

4. Run the pipeline with `DEPLOY` checked and the region you used for Terraform. The deployment checks exactly one worker per tier and waits for database, API and web readiness. Open the `web_url` Terraform output from your trusted client and verify the Todo workflow.

The demo UI is accessible only from the selected CIDR and has no login. Worker and ECR resources incur charges. To remove the lab after testing, archive any data you need, delete the images from the three ECR repositories, and run `terraform destroy` in the same Terraform workspace.
