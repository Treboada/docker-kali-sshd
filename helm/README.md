# kali-sshd Helm chart

Deploys [kali-sshd](https://github.com/Treboada/docker-kali-sshd) — Kali Linux
with the SSH daemon listening as the container process — into Kubernetes.

## Install

Leave `auth.password` empty and the chart generates a random 24 character
password on install and stores it in its own Secret. Upgrades keep the password
that is already in that Secret. The release notes never print it; read it from
the Secret instead:

```sh
helm install kali-sshd ./helm -n kali --create-namespace

kubectl -n kali get secret kali-sshd-kali-sshd \
  -o jsonpath='{.data.KALI_PASS}' | base64 -d
```

To control the password instead, pass your own:

```sh
helm install kali-sshd ./helm -n kali --create-namespace \
  --set auth.password='yourSecretPasswordHere'
```

Prefer a secret you manage yourself when the password should never sit in a
Helm release:

```sh
kubectl create namespace kali
kubectl -n kali create secret generic kali-sshd-auth \
  --from-literal=KALI_PASS='yourSecretPasswordHere'

helm install kali-sshd ./helm -n kali --set auth.existingSecret=kali-sshd-auth
```

### SSH keys

Pass one or more public keys and root can log in with them instead of a
password. `--set-file` avoids the quoting mess of inlining a key with `--set`:

```sh
helm install kali-sshd ./helm -n kali --create-namespace \
  --set-file auth.authorizedKeys="$HOME/.ssh/id_ed25519.pub"

ssh -i ~/.ssh/id_ed25519 -p "$NODE_PORT" root@"$NODE_IP"
```

Several keys are just several lines in the file you point at. The chart renders
them into a ConfigMap which is mounted as `/root/.ssh/authorized_keys` with
`0600`. It is mounted as a file with `subPath`, not as a directory, because the
kubelet creates ConfigMap volume directories as `0777` and sshd's `StrictModes`
rejects a `.ssh` that others can write.

Pod restarts are what refresh the file: `subPath` mounts do not follow ConfigMap
updates, and the `checksum/authorized-keys` annotation rolls the pods on
upgrade.

With `auth.disablePasswordAuthentication` on by default, configuring a key also
writes `PasswordAuthentication no` into `/etc/ssh/sshd_config.d/`. That drop-in
is picked up because the image's `sshd_config` starts with
`Include /etc/ssh/sshd_config.d/*.conf` (verified against
`caligari/kali-sshd:latest`, digest `sha256:e6a3c199…`). The switch is ignored
when no key is configured, so it cannot lock you out on its own. If a key is
wrong you are locked out of sshd: recover with
`helm upgrade --reuse-values --set auth.disablePasswordAuthentication=false`.

To keep the keys in a secret you manage:

```sh
kubectl -n kali create secret generic kali-sshd-keys \
  --from-file=authorized_keys="$HOME/.ssh/id_ed25519.pub"

helm install kali-sshd ./helm -n kali \
  --set auth.existingAuthorizedKeysSecret=kali-sshd-keys
```

## Values

`image.repository`, `image.tag`, `image.pullPolicy`
: Image coordinates. An empty `image.tag` falls back to `Chart.appVersion`, which is `latest`.

`auth.password`, `auth.existingSecret`, `auth.secretKey`
: Root password. Empty `auth.password` means the chart generates one and prints it in the release notes; `auth.existingSecret` delegates to a secret you own; the key defaults to `KALI_PASS`.

`auth.authorizedKeys`, `auth.existingAuthorizedKeysSecret`, `auth.authorizedKeysSecretKey`
: Public keys for root, as `authorized_keys` content. Rendered into a ConfigMap mounted as `/root/.ssh/authorized_keys` via `subPath`; the existing-secret variant takes precedence over the inline value.

`auth.disablePasswordAuthentication`
: `true` by default. Writes a `PasswordAuthentication no` drop-in when keys are configured, and does nothing when there are none.

`ssh.port`
: Port sshd listens on, `10022` by default. Drives `KALI_PORT`, the container port and the Service target port, so they cannot drift apart.

`service.type`, `service.port`, `service.nodePort`, `service.loadBalancerIP`, `service.externalIPs`, `service.annotations`, `service.labels`
: Service shape (`ClusterIP` by default, so it is only reachable inside the cluster). `service.port` defaults to `ssh.port`; an empty `nodePort` lets the cluster allocate one. `service.labels` adds labels to the Service object and wins over the chart ones on collision; the selector is always the chart's own pod labels.

`replicaCount`, `resources`, `nodeSelector`, `tolerations`, `affinity`, `podAnnotations`, `podSecurityContext`, `securityContext`, `imagePullSecrets`
: Standard workload knobs, empty by default.

## Behaviour worth knowing

- With no `auth.password` the chart generates a 24 character alphanumeric password and stores it in the chart-owned Secret, without printing it. Under `helm upgrade` the password already stored in the Secret is reused, so pods do not get silently rotated. Outside a cluster (`helm template`, `--dry-run`) `lookup` returns nothing, so each render generates a new password.
- When `auth.authorizedKeys` is set, the release notes report that the key was installed at `/root/.ssh/authorized_keys`, print the `ssh -i` form of the connection command, and omit the password retrieval command.
- Changing `auth.password` changes the rendered secret, and the `checksum/secret` pod annotation rolls the pods. That only applies when the chart owns the secret; with `auth.existingSecret` you restart the pods yourself.
- Changing the keys or the sshd policy changes the ConfigMap checksums, so pods roll on upgrade. That does not happen with `auth.existingAuthorizedKeysSecret`: the secret is outside the chart, so restart the pods yourself.
- The container runs `sshd` as root with password authentication enabled. The Service is `ClusterIP` by default, reachable only from inside the cluster; set `service.type=NodePort` or `LoadBalancer` to expose it and accept that anything reaching it can attempt a login. Prefer `auth.existingSecret` and `auth.authorizedKeys` over `auth.password`.
- `helm uninstall` removes the chart-owned secret. A secret you created and referenced through `auth.existingSecret` stays behind.

## Uninstall

```sh
helm uninstall kali-sshd -n kali
```
