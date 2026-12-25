<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/opencloud-banner-dark.png">
    <img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/opencloud-banner.png" alt="OpenCloud" width="100%">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/junkerderprovinz/opencloud/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/junkerderprovinz/opencloud/build.yml?branch=main&label=Build&style=for-the-badge&logo=githubactions&logoColor=white" alt="Build" height="36"></a>&nbsp;
  <a href="https://github.com/junkerderprovinz/opencloud/actions/workflows/lint.yml"><img src="https://img.shields.io/github/actions/workflow/status/junkerderprovinz/opencloud/lint.yml?branch=main&label=Lint&style=for-the-badge&logo=githubactions&logoColor=white" alt="Lint" height="36"></a>&nbsp;
  <a href="https://hub.docker.com/r/junkerderprovinz/opencloud"><img src="https://img.shields.io/docker/pulls/junkerderprovinz/opencloud?style=for-the-badge&logo=docker&logoColor=white&label=Pulls&color=20434f" alt="Docker Pulls" height="36"></a>&nbsp;
  <a href="https://github.com/junkerderprovinz/opencloud/pkgs/container/opencloud"><img src="https://img.shields.io/badge/Arch-amd64%20%7C%20arm64-success?style=for-the-badge&logo=linux&logoColor=white" alt="Arch" height="36"></a>&nbsp;
  <a href="https://opencloud.eu"><img src="https://img.shields.io/badge/Upstream-OpenCloud-20434f?style=for-the-badge&logo=owncloud&logoColor=white" alt="OpenCloud" height="36"></a>&nbsp;
  <a href="https://go.dev"><img src="https://img.shields.io/badge/Language-Go-00ADD8?style=for-the-badge&logo=go&logoColor=white" alt="Go" height="36"></a>&nbsp;
  <a href="https://vuejs.org"><img src="https://img.shields.io/badge/Framework-Vue-42b883?style=for-the-badge&logo=vuedotjs&logoColor=white" alt="Vue" height="36"></a>&nbsp;
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-AGPL--3.0-blue?style=for-the-badge&logo=gnu&logoColor=white" alt="License: AGPL-3.0" height="36"></a>
</p>

<br>

<p align="center">
A plug-and-play Docker image that turns the official <b>OpenCloud</b> server into a genuine
one-click Unraid app: it runs the required first-boot <code>init</code> for you, heals the
appdata permissions and honours Unraid's <code>PUID</code>/<code>PGID</code>. No console,
no <code>chown</code>, no config-file editing required.
</p>

<br>

> [!IMPORTANT]
> **Keep every OpenCloud folder off `/mnt/user`.** OpenCloud has no database and writes its metadata and message bus as files all the time. Through Unraid's share layer a large sync can hang that layer, and with it every container on `/mnt/user`, until you reboot. Give Config and Data the SSD pool itself and Files a single array disk.
>
> **[Where Config, Data and Files go →](docs/guide.md#where-config-data-and-files-go)**

<br>

<p><a id="table-of-contents" href="#table-of-contents"><picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/sections/table-of-contents-dark.svg"><img src=".github/assets/sections/table-of-contents.svg" alt="Table of Contents" width="100%"></picture></a></p>

1. [Download](#1-download)
2. [Support](#2-support)
3. [What it looks like](#3-what-it-looks-like)
4. [What it does](#4-what-it-does)
5. [Getting started](#5-getting-started)
6. [How AI is used here](#6-how-ai-is-used-here)

<br>

<p><a id="1-download" href="#1-download"><picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/sections/1-download-dark.svg"><img src=".github/assets/sections/1-download.svg" alt="1. Download" width="100%"></picture></a></p>

<!-- download-buttons: written by scripts/gen_download_buttons.py -->
<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/sections/group-server-dark.svg"><img src=".github/assets/sections/group-server.svg" alt="Server" width="100%"></picture>
</p>
<p align="center">
  <a href="https://ca.unraid.net/apps/opencloud-0z4cxjl1rm24ul"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(-23.082,-20.153,888.064,285.606))" alt="Install from Unraid&#x27;s Community Applications" width="168.773" height="54.278"></a>
  <a href="https://mos-official.net/apps.html?search=OpenCloud"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(890.918,-20.153,888.064,285.606))" alt="Install from the MOS Hub" width="168.773" height="54.278"></a>
  <a href="https://github.com/junkerderprovinz/zimaos-apps#install"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(1804.918,-20.153,888.064,285.606))" alt="Install from the ZimaOS and CasaOS store" width="168.773" height="54.278"></a>
  <a href="https://github.com/junkerderprovinz/truenas-apps#opencloud"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(2718.918,-20.153,888.064,285.606))" alt="Install on TrueNAS with a ready-made YAML file" width="168.773" height="54.278"></a>
  <br>
  <a href="#proxmox-ve"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(3632.918,-20.153,888.064,285.606))" alt="Run it on Proxmox VE" width="168.773" height="54.278"></a>
  <a href="#synology"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(4546.918,-20.153,888.064,285.606))" alt="Run it on a Synology NAS" width="168.773" height="54.278"></a>
  <a href="#qnap"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(5460.918,-20.153,888.064,285.606))" alt="Run it on a QNAP NAS" width="168.773" height="54.278"></a>
  <a href="#ugreen"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(6374.918,-20.153,888.064,285.606))" alt="Run it on a UGREEN NAS" width="168.773" height="54.278"></a>
  <br>
  <a href="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/compose.yaml"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(7288.918,-20.153,888.064,285.606))" alt="Download the docker-compose file" width="168.773" height="54.278"></a>
  <a href="https://github.com/junkerderprovinz/opencloud/releases/latest"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(8202.918,-20.153,888.064,285.606))" alt="Download the source archive" width="168.773" height="54.278"></a>
</p>
<!-- /download-buttons -->

<br>

<p><a id="2-support" href="#2-support"><picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/sections/2-support-dark.svg"><img src=".github/assets/sections/2-support.svg" alt="2. Support" width="100%"></picture></a></p>

<p align="center">
A one-knight job: I build it, keep it running, work through the issues and add what people ask for, until nothing is missing. It is free, with no accounts, no telemetry, no ads and no paid tier. No asterisk anywhere. Nothing readable ever leaves your own walls. Forged on evenings and weekends, with heart and stubbornness.
</p>

<p align="center">
If it has earned a place on your server or computer, toss a coin to your knight: it helps cover the costs and keeps the project alive. It also makes this knight's heart beat a little faster. Three ways below, whichever suits you.
</p>

<!-- give-buttons: written by scripts/gen_download_buttons.py -->
<p align="center">
  <a href="https://buymeacoffee.com/junkerderprovinz"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(9116.918,-20.153,888.064,285.606))" alt="Buy me a coffee" width="168.773" height="54.278"></a>
  <a href="https://www.paypal.com/donate/?hosted_button_id=76FVV52TKXTUS"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(10030.918,-20.153,888.064,285.606))" alt="PayPal" width="168.773" height="54.278"></a>
  <a href="https://junkerderprovinz.github.io/junkerderprovinz/"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/download-buttons/buttons.svg?v=5913d744af30#svgView(viewBox(10944.918,-20.153,888.064,285.606))" alt="Donate with crypto" width="168.773" height="54.278"></a>
</p>
<!-- /give-buttons -->

<br>

<p><a id="3-what-it-looks-like" href="#3-what-it-looks-like"><picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/sections/3-what-it-looks-like-dark.svg"><img src=".github/assets/sections/3-what-it-looks-like.svg" alt="3. What it looks like" width="100%"></picture></a></p>

The files and documents in these pictures are made up. The two photos are stills from Blender's open movies Big Buck Bunny and Sintel (CC BY 3.0, Blender Foundation).

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/screenshots/opencloud-1.png"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/screenshots/opencloud-1-light.png" alt="The personal space of OpenCloud in dark mode with five folders, two pictures, a drawing, two Word documents, a spreadsheet and a packing list" width="100%"></picture></p>

### Your files, on your own server

Folders, photos and documents live at home and open in any browser. OpenCloud on Unraid is set up from a single template.

<br>

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/screenshots/opencloud-2.png"><img src="https://raw.githubusercontent.com/junkerderprovinz/opencloud/main/.github/assets/screenshots/opencloud-2-light.png" alt="A Word document with the plan and material list for a garden shed, open for editing in Euro Office inside OpenCloud" width="100%"></picture></p>

### Open it, edit it, done

Click a document and it opens in Euro Office, right inside OpenCloud. Nothing to download and nothing to upload again.

<br>

<p><a id="4-what-it-does" href="#4-what-it-does"><picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/sections/4-what-it-does-dark.svg"><img src=".github/assets/sections/4-what-it-does.svg" alt="4. What it does" width="100%"></picture></a></p>

[OpenCloud](https://opencloud.eu) is a self-hosted file sync and share platform from the ownCloud Infinite Scale family. The official [`opencloudeu/opencloud`](https://hub.docker.com/r/opencloudeu/opencloud) image runs as a fixed user without `PUID`/`PGID`, so on Unraid's root-owned folders the first start fails with "permission denied", and it needs `opencloud init` run by hand. This image is the unmodified upstream one with a small entrypoint in front:

- **Starts on the first try.** It runs `opencloud init` once, hands the config and data folders to `PUID`:`PGID` (Unraid's `nobody:users` by default) and drops to that user.
- **On OpenCloud's rolling line.** It follows the releases that stay free and get every fix, about every three weeks, and is rebuilt every week for amd64 and arm64. OpenCloud's production releases need a subscription from April 2027, so `:production` names the same image and older installs keep getting updates. `:latest` is this image's newest release.
- **Web office in three fields.** Pick [Euro Office](https://github.com/junkerderprovinz/euro-office), Collabora or OnlyOffice, and the container wires up OpenCloud's collaboration service, the proxy routes and the Content-Security-Policy. Euro Office runs under OpenCloud's own address, so it needs no certificate of its own.
- **Sign-in through your own login provider.** Give it the address of Authentik, Keycloak, Pocket ID or another OpenID Connect provider and a client ID, and OpenCloud uses that sign-in instead of its own. Accounts appear at the first sign-in, and roles can come from the provider as well.
- **Files apart from Data.** An optional **Files** path keeps your files on an array disk while the message bus, search index and accounts stay on a fast pool. The log warns at startup when either path goes through Unraid's share layer.
- **A search index that cannot stop the server.** An index OpenCloud could not open is moved aside before the start and rebuilt in the background.
- **Branding, if you want it.** An optional app lets admins set the name, slogan, logos, favicon and login background from the web interface.

<br>

<p><a id="5-getting-started" href="#5-getting-started"><picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/sections/5-getting-started-dark.svg"><img src=".github/assets/sections/5-getting-started.svg" alt="5. Getting started" width="100%"></picture></a></p>

1. Install **OpenCloud** from [Community Applications](https://ca.unraid.net/apps/opencloud-0z4cxjl1rm24ul).
2. Set **Admin Password**, and set **Public URL** to the address clients use, for example `https://192.168.1.10:9200`. It has to be https, and Unraid does not fill it in.
3. Set **Config**, **Data** and, if you need it, **Files** before the first start, as described in [Where Config, Data and Files go](docs/guide.md#where-config-data-and-files-go).
4. Click **Apply** and wait for `OPENCLOUD IS READY` in the log. Then open the Public URL, accept the self-signed certificate once and sign in as `admin`.

Without Unraid:

```bash
docker run -d --name opencloud \
  -p 9200:9200 \
  -e IDM_ADMIN_PASSWORD='change-me-please' \
  -e OC_URL='https://192.168.1.10:9200' \
  -e OC_INSECURE=true \
  -v /path/to/config:/etc/opencloud \
  -v /path/to/data:/var/lib/opencloud \
  --restart unless-stopped \
  junkerderprovinz/opencloud:rolling
```

**Editing documents.** Install [Euro Office](https://github.com/junkerderprovinz/euro-office) and set its JWT secret. Here, set **Web office suite** to `euro-office`, **Office document server URL** to the address its WebUI button opens, such as `http://192.168.1.10:9900`, and **Office WOPI secret** to the same text as that JWT secret. Collabora and OnlyOffice load the editor straight from their own server, so for them the URL has to be https.

**Signing in through Authentik, Keycloak or Pocket ID.** Create a public client there, then set **Login provider URL** and **Login client ID** in the advanced settings. The [guide](docs/guide.md#sign-in-through-your-own-login-provider-optional) lists the redirect addresses to allow and how roles come across.

**Behind a reverse proxy** that terminates TLS, set `PROXY_TLS=false`, `OC_URL` to the external address and `OC_INSECURE=false`, and point the proxy at port 9200.

Configuration, Files and S3, the web office, virus scanning, sign-in through your own provider, the reverse proxy, updating and troubleshooting are explained step by step in the [guide](docs/guide.md).

### Other Docker hosts

[compose.yaml](compose.yaml) runs OpenCloud on any Linux server with Docker. Put it in a folder of its own, fill in every value marked `required` and start it with `docker compose up -d`. The folders are created next to the file.

- **Synology:** see [Synology](#synology) below.
- **QNAP:** see [QNAP](#qnap) below.
- **UGREEN:** see [UGREEN](#ugreen) below.
- **Proxmox:** see [Proxmox VE](#proxmox-ve) below.
- **MOS:** install OpenCloud from the [MOS Hub](https://mos-official.net/apps.html?search=OpenCloud).
- **ZimaOS and CasaOS:** add the [community store](https://github.com/junkerderprovinz/zimaos-apps#install) and install OpenCloud from it.

### Proxmox VE

OpenCloud runs on Proxmox VE 9.2 from its image, tested there. Proxmox 9.1 and newer turn the container image into a container of its own. Without the Docker layer, OpenCloud needs less memory and disk, and Proxmox backs it up together with its container. Its data stays in folders under `/srv/opencloud` on the host. Proxmox still calls this a technology preview.

```bash
IDM_ADMIN_PASSWORD='choose-one' OC_URL='https://192.168.1.51:9200' NET='ip=192.168.1.51/24,gw=192.168.1.1' bash <(curl -fsSL https://raw.githubusercontent.com/junkerderprovinz/proxmox-apps/main/image.sh) install opencloud
```

To update, run the same line with `update` in place of `install`. It replaces the container and keeps the folders and the address. The values in front of the command are only needed the first time.

Docker works just as well, nothing is wrong with it. Create a container with Docker using the Community Scripts and start the compose file in it, as under [Other Docker hosts](#other-docker-hosts):

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/ct/docker.sh)"
```

For a virtual machine instead, take `vm/docker-vm.sh` from the same place.

### Synology

In Container Manager (DSM 7.2 or newer), open **Project** and click **Create**. Pick a folder for OpenCloud and upload [compose.yaml](compose.yaml). Container Manager does not create missing folders, so create the ones the file names under `volumes` in File Station first.

### QNAP

In Container Station, open **Applications** and click **Create**. Paste [compose.yaml](compose.yaml) and point the folders under `volumes` at a share, for example `/share/Container/opencloud`.

### UGREEN

In the Docker app of UGOS Pro, open **Project** and click **Create**. Pick a folder for OpenCloud and paste [compose.yaml](compose.yaml).

On its first start the container takes over the folders under `volumes`. Set `PUID` and `PGID` to your own user's IDs so the files stay yours and you can still open them over the network. `id` over SSH shows them, and the first user on a Synology is usually 1026 in group 100.

<sub>The Synology logo is a trademark of Synology Inc. and the QNAP logo a trademark of QNAP Systems, Inc., both registered in Taiwan and other regions.</sub>

<br>

<p><a id="6-how-ai-is-used-here" href="#6-how-ai-is-used-here"><picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/sections/6-how-ai-is-used-here-dark.svg"><img src=".github/assets/sections/6-how-ai-is-used-here.svg" alt="6. How AI is used here" width="100%"></picture></a></p>

One knight builds this, and AI is one of the tools I work with, the same way I work with an editor or a compiler. It helps me write code and documentation and it checks my work, and that saves me a good many evenings. It does not make the decisions, though. I read and understand everything before it ships, and if something here breaks, that is on me and not on the tool.

You do not have to take my word for it. The code is open and every release note is written by hand. The issue tracker shows how problems actually get handled, including the ones I got wrong the first time. If you find something that is not right, open an issue and I will look at it.

<br>

Questions, bugs, ideas or feature requests? Please [open a GitHub issue](https://github.com/junkerderprovinz/opencloud/issues).

<br>

<sub>The AGPL-3.0 covers this wrapper only. OpenCloud and the bundled `gosu` are Apache-2.0, see [NOTICE](NOTICE). The OpenCloud logo and wordmark belong to OpenCloud GmbH and are used unmodified to name the upstream project. This packaging is not affiliated with or endorsed by OpenCloud GmbH.</sub>
