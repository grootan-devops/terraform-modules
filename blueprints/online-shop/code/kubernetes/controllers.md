# What the pipeline installs once in the cluster

Terraform makes the roles, and Helm the programs. All three need a way to the private address of the cluster: a runner in the network, the VPN of the
team, or [Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-sessions-start.html) over a server.

| Program | Why | Service account, in `kube-system` |
| --- | --- | --- |
| [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/latest/deploy/installation/) | Enters the pods into the target group | `aws-load-balancer-controller` |
| [Cluster Autoscaler](https://github.com/kubernetes/autoscaler/tree/master/charts/cluster-autoscaler) | Adds and removes servers | `cluster-autoscaler` |

```bash
aws eks update-kubeconfig --name "$CLUSTER"

helm repo add eks https://aws.github.io/eks-charts
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller --namespace kube-system \
  --set clusterName="$CLUSTER" --set vpcId="$VPC_ID" --set region="$AWS_REGION" \
  --set enableShield=false --set enableWaf=false --set enableWafv2=false --set createIngressClassResource=false \
  --set serviceAccount.name=aws-load-balancer-controller

helm repo add autoscaler https://kubernetes.github.io/autoscaler
helm upgrade --install cluster-autoscaler autoscaler/cluster-autoscaler --namespace kube-system \
  --set autoDiscovery.clusterName="$CLUSTER" --set awsRegion="$AWS_REGION" --set rbac.serviceAccount.name=cluster-autoscaler
```

The role of the controller may only enter pods into the target group of this project. An `Ingress` therefore makes no new load balancer: that is on purpose.
