# Deploy on Fly.io

About 5 minutes. One small machine and a 1 GB volume are enough for dozens of Macs.

1. Install `flyctl` and sign in: `fly auth login`.
2. In a clone of this repository, create the app without deploying it:

   ```sh
   fly launch --no-deploy --name <your-homerun> --region ams
   ```

   Keep the Dockerfile it finds. Replace the generated `fly.toml` with:

   ```toml
   app = "<your-homerun>"
   primary_region = "ams"

   [env]
     HOMERUN_PUBLIC_URL = "https://<your-homerun>.fly.dev"

   [mounts]
     source = "homerun_data"
     destination = "/data"

   [http_service]
     internal_port = 8080
     force_https = true
     # Webhooks and Macs must always reach it, and queued jobs are held in memory.
     auto_stop_machines = "off"
     min_machines_running = 1

   [[http_service.checks]]
     path = "/v1/status"
     interval = "30s"
     timeout = "5s"
   ```

3. Create the volume and deploy. Run exactly one machine: sessions and the audit log live on its volume.

   ```sh
   fly volumes create homerun_data --size 1 --region ams
   fly deploy --ha=false
   ```

4. Find the setup code in the log and open the setup page:

   ```sh
   fly logs | grep "/setup"
   ```

   Open the URL it prints and follow the README's steps from there.

To keep the App key out of the volume, create the App yourself and use `fly secrets set GITHUB_APP_ID=…
GITHUB_PRIVATE_KEY="$(cat key.pem)" GITHUB_CLIENT_ID=… GITHUB_CLIENT_SECRET=… GITHUB_WEBHOOK_SECRET=…`
instead of the setup page (see [Security](Security.md)).

Updating: `git pull && fly deploy`. Read [Upgrading](Upgrading.md) first.
