# ADR-0001: Run APW release signing on GitHub-hosted macOS

Status: Proposed
Date: 2026-12-22

## Context
APW is public. Its release job depends on a private self-hosted Mac with preinstalled Sparkle tools. Keeping that dependency conflicts with Fleet's public-repository isolation policy. Switching the runner label alone would leave appcast generation dependent on missing tools.

## Decision proposed
Use GitHub-hosted macos-15 with Xcode 16.4 for the release job. Install Sparkle 2.9.4 into a temporary directory, verify its pinned SHA-256 before extraction and check the tools before use. Retain the universal build, Apple signing and notarization requirements for version tags, temporary keychain cleanup and existing publication conditions. Do not grant public repositories private runner access.

## Consequences and verification
Trust shifts to the hosted image and its software supply chain. Image changes or unavailable downloads may stop releases. A checksum mismatch must fail the job. The exit trap attempts keychain deletion; it does not prove cleanup succeeded.

Manual dispatch is not a dry run: the appcast step references the signing secret and the release upload step has no explicit tag condition. Validate the installer and universal build separately without release credentials or publish permissions. Require independent review before promotion. Verify signing, notarization, appcast signatures and cleanup during an authorized release only.

## Recovery
If validation fails, hold publication and repair the hosted job. Do not restore access to the private pool as an automatic fallback.
