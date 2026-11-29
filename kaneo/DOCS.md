# Kaneo

[Kaneo](https://kaneo.app) is a simple, open source kanban and project
management app. This app runs Kaneo together with its own PostgreSQL database,
so there is nothing else to install.

## First start

1. Set **client_url** to the address you open Kaneo with, for example
   `http://192.168.0.5:5173`. Links, logins and the MCP server use it, so it
   must match what's in your browser bar.
2. Start the app and open the web UI.
3. Sign up. The first account is yours.
4. Turn on **disable_registration** and restart, so nobody else on your network
   can create an account.

## Options

| Option                 | Description                                              |
| ---------------------- | -------------------------------------------------------- |
| `client_url`           | Public address of Kaneo, without a trailing slash        |
| `disable_registration` | Block new sign-ups once your own account exists          |

## AI tools (MCP)

Kaneo exposes an MCP endpoint at `<client_url>/api/mcp`. For Claude Code over
plain HTTP on your home network, the stdio package is the most reliable:

```bash
claude mcp add kaneo --scope user -e KANEO_API_URL=http://192.168.0.5:5173 -- npx -y @kaneo/mcp serve
```

The first tool call opens a browser page in Kaneo to approve the device.

## Data and backups

Everything (database, generated secrets) is stored in the app's `/data`
folder and is included in Home Assistant backups. Backups of this app are
"cold": Home Assistant stops Kaneo for a few seconds while it copies the data,
so the database is always consistent.

## Updating Kaneo

Bump the image tag in `build.yaml` and the `version` in `config.yaml`, push,
then update the app in Home Assistant.
