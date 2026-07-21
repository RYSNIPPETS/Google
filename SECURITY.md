# Security Policy

## Supported Versions

This project is not currently published as a versioned package. Security fixes are applied only to the latest code on the `main` branch.

| Code | Supported |
| --- | --- |
| Latest commit on `main` | Yes |
| Older commits and forks | No |

## Reporting a Vulnerability

Please do not report security vulnerabilities through a public GitHub issue.

Instead, use GitHub's private vulnerability reporting:

1. Open the repository's **Security and quality** tab.
2. Select **Advisories**.
3. Click **Report a vulnerability**.

Please include:

- The affected script or file.
- The commit or branch tested.
- A description of the vulnerability and its potential impact.
- Steps needed to reproduce it.
- A minimal proof of concept, if available.
- Any suggested mitigation or fix.

Do not include active API keys, access tokens, personal data, or precise location data in the report. Redact sensitive values before submitting evidence.

You should receive an acknowledgment within 7 days. We will provide status updates as the issue is investigated and coordinate disclosure with the reporter when practical.

## API Key Exposure

This project uses user-provided Google API keys stored in environment variables.

If an API key has been exposed:

1. Revoke or rotate it immediately in Google Cloud.
2. Review the key's usage and billing activity.
3. Restrict the replacement key to only the required APIs, applications, and environments.
4. Privately report the exposure if it originated from this repository.

Never commit API keys or other credentials to this repository.

## Scope

Examples of security issues that should be reported privately include:

- Unintended command or code execution.
- Disclosure of API keys, credentials, or sensitive location data.
- Unsafe handling of untrusted input.
- Requests being sent to an unintended service or endpoint.
- A vulnerability that could cause actions beyond those requested by the user.

Ordinary bugs without a security impact may be reported through a public GitHub issue.

## Third-Party Services

This is an independent project and is not affiliated with or endorsed by Google.

Vulnerabilities in Google products, Google Cloud, or Google APIs should be reported directly through [Google Bug Hunters](https://bughunters.google.com/), rather than to this repository.
