#!/usr/bin/env python3
"""Fetch FitTrack-iOS CI secrets from Doppler in memory with legacy env fallback.

Zero external dependencies (Python 3 stdlib only). Never prints secret values.
Usage:
  python3 scripts/ci_fetch_secrets.py --generate-plists
  python3 scripts/ci_fetch_secrets.py --run-with-gh-token -- <cmd...>
"""

import base64
import json
import os
import plistlib
import subprocess
import sys
import urllib.error
import urllib.request

DOPPLER_DOWNLOAD_URL = os.environ.get(
    "DOPPLER_DOWNLOAD_URL",
    "https://api.doppler.com/v3/configs/config/secrets/download?format=json",
)


def fetch_doppler_secrets():
    token = os.environ.get("DOPPLER_TOKEN", "").strip()
    if not token:
        return {}, "legacy env"

    req = urllib.request.Request(
        DOPPLER_DOWNLOAD_URL,
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/json",
        },
        method="GET",
    )
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            if isinstance(data, dict):
                return data, "Doppler"
    except urllib.error.HTTPError as exc:
        print(f"WARNING: Doppler fetch returned HTTP {exc.code}; falling back to legacy env vars.", file=sys.stderr)
    except Exception as exc:
        print(f"WARNING: Doppler fetch failed ({type(exc).__name__}); falling back to legacy env vars.", file=sys.stderr)
    return {}, "legacy env (fallback)"


def resolve(doppler_data, key):
    val = doppler_data.get(key)
    if isinstance(val, str) and val.strip():
        return val.strip()
    env_val = os.environ.get(key, "")
    return env_val.strip() if env_val else ""


def generate_plists():
    doppler_data, source = fetch_doppler_secrets()
    resources_dir = os.path.join("FitTrack", "Resources")
    os.makedirs(resources_dir, exist_ok=True)
    generated = []

    gs_b64 = resolve(doppler_data, "GOOGLE_SERVICE_INFO_PLIST_BASE64")
    if gs_b64:
        gs_path = os.path.join(resources_dir, "GoogleService-Info.plist")
        with open(gs_path, "wb") as f:
            f.write(base64.b64decode(gs_b64))
        generated.append("GoogleService-Info.plist")
    else:
        print("WARNING: GOOGLE_SERVICE_INFO_PLIST_BASE64 is not set. Building in offline-first mode.")

    ai_proxy = resolve(doppler_data, "AI_PROXY_URL")
    gemini_key = resolve(doppler_data, "GEMINI_API_KEY")
    if ai_proxy or gemini_key:
        ai_cfg = {}
        if ai_proxy:
            ai_cfg["AI_PROXY_URL"] = ai_proxy
        if gemini_key:
            ai_cfg["GEMINI_API_KEY"] = gemini_key
        ai_path = os.path.join(resources_dir, "AIConfig.plist")
        with open(ai_path, "wb") as f:
            plistlib.dump(ai_cfg, f)
        generated.append("AIConfig.plist")
    else:
        print("INFO: AI_PROXY_URL / GEMINI_API_KEY is not set. Custom Exercise AI will use Offline Smart Fill.")

    spotify_id = resolve(doppler_data, "SPOTIFY_CLIENT_ID")
    if spotify_id:
        sp_cfg = {
            "SPOTIFY_CLIENT_ID": spotify_id,
            "SPOTIFY_REDIRECT_URI": "fittrack-spotify://callback",
        }
        sp_path = os.path.join(resources_dir, "SpotifyConfig.plist")
        with open(sp_path, "wb") as f:
            plistlib.dump(sp_cfg, f)
        generated.append("SpotifyConfig.plist")
    else:
        print("INFO: SPOTIFY_CLIENT_ID is not set. Spotify App Remote will show unconfigured state.")

    if generated:
        print(f"Generated plists from {source}: {', '.join(generated)}")
    else:
        print(f"No plists generated (source checked: {source}).")


def run_with_gh_token(cmd):
    if not cmd:
        print("ERROR: Missing command after --run-with-gh-token --", file=sys.stderr)
        return 2

    doppler_data, source = fetch_doppler_secrets()
    token = resolve(doppler_data, "GITHUB_PAT") or resolve(doppler_data, "GH_TOKEN")
    if not token:
        print("WARNING: GITHUB_PAT / GH_TOKEN is not set. Skipping GitHub Release and source.json update.")
        return 0

    print(f"Resolved GitHub token from {source}; launching release publisher...")
    env = os.environ.copy()
    env["GH_TOKEN"] = token
    env["GITHUB_PAT"] = token
    result = subprocess.run(cmd, env=env)
    return result.returncode


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__.strip(), file=sys.stderr)
        return 2

    if args[0] == "--generate-plists":
        generate_plists()
        return 0

    if args[0] == "--run-with-gh-token":
        if "--" in args:
            cmd = args[args.index("--") + 1:]
        else:
            cmd = args[1:]
        return run_with_gh_token(cmd)

    print(f"Unknown option: {args[0]}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
