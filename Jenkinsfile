pipeline {
    agent { label 'docker-aws' }
    options {
        disableConcurrentBuilds()
        timeout(time: 45, unit: 'MINUTES')
    }
    parameters {
        string(name: 'AWS_REGION', defaultValue: 'us-east-1', description: 'Region containing EC2 and ECR')
        string(name: 'APP_COMMIT', defaultValue: '5eebbdb1827fcf0da643b0352eaf8da704428445', description: 'Full project 207 Git commit SHA')
        booleanParam(name: 'DEPLOY', defaultValue: false, description: 'Publish and deploy to AWS')
    }
    stages {
        stage('Checkout application') {
            steps {
                sh '''
                    set -eu
                    printf '%s\n' "$APP_COMMIT" | grep -Eq '^[0-9a-f]{40}$'
                    rm -rf pern
                    git clone --quiet https://github.com/iam-oluchukwu/207-ansible-pern-deployment.git pern
                    git -C pern checkout --quiet --detach "$APP_COMMIT"
                '''
            }
        }
        stage('Build and smoke test locally') {
            steps {
                sh '''
                    set -eu
                    cd pern
                    export COMPOSE_PROJECT_NAME=pern-ci-$BUILD_NUMBER
                    trap 'docker compose down --volumes' EXIT
                    docker compose up --build -d
                    python3 ../smoke.py http://127.0.0.1:3000/api
                '''
            }
        }
        stage('Publish images') {
            when { expression { params.DEPLOY } }
            steps {
                script {
                    env.REGISTRY = sh(
                        script: 'aws ecr describe-repositories --region "$AWS_REGION" --repository-names pern-web --query "repositories[0].repositoryUri" --output text | cut -d/ -f1',
                        returnStdout: true
                    ).trim()
                    env.IMAGE_TAG = env.BUILD_NUMBER + '-' + params.APP_COMMIT.take(12)
                }
                sh '''
                    set -eu
                    test -n "$REGISTRY"
                    DOCKER_CONFIG="$(mktemp -d)"
                    export DOCKER_CONFIG
                    trap 'rm -rf "$DOCKER_CONFIG"' EXIT
                    aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$REGISTRY"
                    for tier in database api web; do
                        image="$REGISTRY/pern-$tier:$IMAGE_TAG"
                        docker tag "pern-ci-$BUILD_NUMBER-$tier" "$image"
                        docker push "$image"
                    done
                '''
            }
        }
        stage('Deploy to EC2') {
            when { expression { params.DEPLOY } }
            steps {
                withCredentials([
                    sshUserPrivateKey(credentialsId: 'pern-ec2-ssh', keyFileVariable: 'EC2_SSH_KEY'),
                    file(credentialsId: 'pern-known-hosts', variable: 'EC2_KNOWN_HOSTS'),
                    file(credentialsId: 'pern-vault-password', variable: 'VAULT_PASSWORD_FILE'),
                    file(credentialsId: 'pern-vault-vars', variable: 'VAULT_VARS_FILE')
                ]) {
                    sh '''
                        set -eu
                        export AWS_DEFAULT_REGION="$AWS_REGION"
                        cd pern/ansible
                        ansible-galaxy collection install -r requirements.yml
                        ansible-inventory --list | python3 -c 'import json, sys; data = json.load(sys.stdin); missing = [tier for tier in ("database", "api", "web") if len(data.get("tier_" + tier, {}).get("hosts", [])) != 1]; sys.exit("Expected one worker per tier. Check: " + ", ".join(missing) if missing else 0)'
                        ansible-playbook site.yml --private-key "$EC2_SSH_KEY" \
                          --ssh-common-args "-o UserKnownHostsFile=$EC2_KNOWN_HOSTS" \
                          --vault-password-file "$VAULT_PASSWORD_FILE" \
                          -e "@$VAULT_VARS_FILE" \
                          -e "pern_registry=$REGISTRY pern_aws_region=$AWS_REGION pern_image_tag=$IMAGE_TAG"
                    '''
                }
            }
        }
    }
}
