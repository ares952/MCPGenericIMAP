---
name: imap-mcp-deploy
description: Plan, deploy, verify, or roll back this repository's Docker Compose IMAP MCP server and its OpenAI Secure MCP Tunnel on an authorized host.
---

# Deploy IMAP MCP

## Establish the target

- Identify the authorized host, checkout, Compose project, and Git commit or tag. Use the same Compose project, project directory, and environment options throughout. A deployment plan or status check calls for read-only inspection. Build or recreate services only within an authorized deployment.
- Read [compose.yaml](../../compose.yaml) and the [configuration instructions](../../README.md#configuration-and-secrets). Choose `mcp-server` for the application alone or `mcp-server tunnel-client` for a deployment that includes the tunnel. `mcp-server-dev` is the development profile with a source mount.
- Check the checkout and effective inputs before building. Ensure Git work in progress cannot enter the build. Confirm a protected `.env` and `secrets/imap_password` are available on the target. For a tunnel build, also check that the tunnel ID is configured, `secrets/control_plane_api_key` is protected, and `tunnel-client/tunnel-client` comes from the approved release for the host architecture. Record the binary's release and SHA-256 checksum. Use configuration validation in quiet mode and report missing inputs by name only.
- Before building, record each affected running container's image ID and image reference, and the previously deployed commit if established. Get the container ID with `docker compose ps -q SERVICE` and inspect it with `docker inspect --format '{{.Image}} {{.Config.Image}}' CONTAINER_ID`. Retain the prior images and Compose definition for rollback. Verify deployed source identity separately from the checkout when the two may differ.

## Build and start

From the target directory, select the services within scope. The example deploys the application alone. Include `tunnel-client` in the array when the deployment also covers it.

```bash
services=(mcp-server)
docker compose config --quiet &&
docker compose build "${services[@]}" &&
docker compose up -d --no-build --wait --wait-timeout 120 "${services[@]}" &&
docker compose ps "${services[@]}"
```

Run each step only after the previous one succeeds. The tunnel depends on a healthy `mcp-server`. If a request covers only the tunnel and its application dependency is already verified healthy, use `docker compose build tunnel-client` and `docker compose up -d --no-build --no-deps --wait --wait-timeout 120 tunnel-client` to keep the application out of the recreation.

## Verify the deployed service

- Confirm the running image IDs against the built images. Compose's application health check verifies a TCP connection. Use the [MCP verification instructions](../../README.md#verification) against the effective localhost port to discover exactly five read-only tools and call `health_check`.
- For a tunnel deployment, use the effective `MCP_TUNNEL_PORT` (default `8702`). Require successful HTTP responses from both status endpoints. If ChatGPT Work acceptance is in scope, exercise the existing connection by calling `health_check` through it. Inspect logs only as needed and report sanitized diagnostics.

  ```bash
  curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8702/healthz
  curl --fail --silent --show-error --max-time 5 http://127.0.0.1:8702/readyz
  ```

- MCP `health_check` verifies the MCP process without contacting IMAP. For authorized IMAP acceptance, use the [disposable-account test](../../README.md#verification) and verify read-only behavior with fixture mail when that is in scope.

## Recover and report

If verification fails, identify the failing layer and decide whether an in-scope correction or rollback is appropriate. When rolling back, restore the previous Compose definition if it changed and use the same project and protected configuration. Reapply each service image tag with `docker image tag PREVIOUS_IMAGE_ID PREVIOUS_IMAGE_REF`. Recreate the selected services with `docker compose up -d --no-build --force-recreate --wait --wait-timeout 120` and their service names. For a tunnel-only rollback, add `--no-deps` after confirming the application dependency is healthy. Recheck the affected endpoints. When the prior images or configuration cannot be established, report the missing rollback inputs before attempting a replacement.

Report the target, deployed commit, running image IDs, tunnel binary version when relevant, and the status of each verification performed.
