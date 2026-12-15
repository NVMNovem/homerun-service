# Deploy on Railway

Novem's shared instance runs here. Its usage costs about $1 a month, which the Hobby plan's included $5 covers.

1. In Railway, choose **New project → Deploy from GitHub repo** and pick this repository.
   `railway.json` makes Railway build the Dockerfile and check `/v1/status`.
2. In the service's **Settings → Networking**, generate a domain or add your own, for example `homerun.example.com`.
3. Right-click the service, choose **Attach volume**, and set the mount path to `/data`. 1 GB is plenty.
4. Under **Variables**, set:

   | Variable | Value |
   |---|---|
   | `HOMERUN_PUBLIC_URL` | `https://<the domain from step 2>` |
   | `HOMERUN_PUBLIC_APP` | `true` only for a shared instance that any account may install; leave it out for your own |

   Railway sets `PORT` itself.
5. Deploy. Under **Deployments → View logs**, find the line with `/setup?code=`, open that URL, and
   follow the README's steps from there.

Keep **one replica**: sessions and the audit log live on the volume.

Updating: Railway redeploys whenever `main` changes. Read [Upgrading](Upgrading.md) before you merge.
