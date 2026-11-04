# What this repository contains, and what it does not license

This repository holds guides, scripts and a Docker Compose setup for running Minimal and its license relay. It contains no open-source license of its own. **Nothing here is a grant of license to the Littlebit Labs software it describes.**

## Terms

Your use of Minimal, the license relay and the files in this repository is governed by your Minimal license agreement with Littlebit Labs, the [Terms of Service](https://littlebitlabs.com/company/terms), the [Privacy Policy](https://littlebitlabs.com/company/privacy) and the [Consent Notice](https://littlebitlabs.com/company/consent-notice). You need your own license files from the [license portal](https://license.littlebitlabs.com). A trial license is for evaluation.

The guides, scripts and compose file are published so you can read what you are about to run.

## What is not in this repository

| What | Where it comes from | Terms |
|---|---|---|
| **Minimal** and **Relay** programs | Not in this repo. `compose/fetch-binaries.sh` downloads them from the Littlebit Labs artifacts registry, and the non-Docker guides use the license portal | Littlebit Labs software, under the terms above |
| **Database schema** (`postgres.sql`) | Not in this repo. Downloaded from the artifacts registry by `fetch-binaries.sh` | Littlebit Labs terms |
| **Config templates** (`compose/templates/*.tpl`) | In this repo. Derived from the sample configuration files that ship with Minimal and Relay, with placeholders in place of values | They follow the terms of the files they are derived from |
| **Third-party software** | Docker images and packages pulled at build or run time: Debian, PostgreSQL, pgvector, pg_cron, curl, Docker, and others | Each under its own license; the texts ship with the software |

## Trademarks

Product names are used here only to say what the guides work with. This repository gives no rights to Minimal, Relay, the schema, or any Littlebit Labs trademark, name or logo.
