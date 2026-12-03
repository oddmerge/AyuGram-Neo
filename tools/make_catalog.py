#!/usr/bin/env python3
"""Builds the index (ayugram-plugins.json) of a plugin catalog from a folder of plugins.

    python3 tools/make_catalog.py plugins/src \\
        --base-url https://raw.githubusercontent.com/OWNER/REPOSITORY/HEAD/src \\
        --name "My plugins" --output plugins/ayugram-plugins.json

Every *.js file in the folder is one plugin; its manifest is the block of `// @key value` comments at the top. The index
lists each plugin with the SHA-256 of its file, which the app checks before it installs anything, so run this again
whenever a plugin changes. Publish the index and the plugins in a GitHub repository (or anywhere over https) and add
the repository in AyuGram: AyuGram settings > Advanced > Plugin catalog.
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

PERMISSIONS = ["messages.read", "messages.send", "messages.intercept", "account.basic", "ui.inject", "network.client", "notifications", "appearance", "larp"]
ID = re.compile(r"^[a-z0-9][a-z0-9._-]{0,63}$")
HOST = re.compile(r"^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$")
MAX_PLUGIN_BYTES = 8 * 1024 * 1024


def read_manifest(source: str) -> dict:
    """The `// @key value` block at the top of a plugin, read the way the app reads it."""
    fields = {}
    for raw in source.splitlines()[:60]:
        line = raw.strip()
        if not line.startswith("//"):
            if not line or line.startswith("/*") or line.startswith("*"):
                continue
            break
        body = line[2:].strip()
        if not body.startswith("@"):
            continue
        parts = body[1:].split(" ", 1)
        if len(parts) == 2:
            fields[parts[0].lower()] = parts[1].strip()
    return fields


def words(value: str) -> list:
    return [item.strip().lower() for item in re.split(r"[,\s]+", value or "") if item.strip()]


def describe(path: Path, base_url: str) -> dict:
    data = path.read_bytes()
    manifest = read_manifest(data.decode("utf-8"))
    problems = []
    plugin_id = manifest.get("id", "")
    if not ID.match(plugin_id):
        problems.append("@id must be lowercase letters, digits, '.', '-' or '_' (at most 64 characters)")
    for key in ("name", "version"):
        if not manifest.get(key):
            problems.append(f"@{key} is missing")
    permissions = words(manifest.get("permissions", ""))
    unknown = [item for item in permissions if item not in PERMISSIONS]
    if unknown:
        problems.append("unknown permissions: " + ", ".join(unknown))
    domains = words(manifest.get("domains", ""))
    bad_domains = [item for item in domains if not HOST.match(item.removeprefix("*."))]
    if bad_domains:
        problems.append("not a domain: " + ", ".join(bad_domains))
    if "network.client" in permissions and not domains:
        problems.append("network.client needs @domains, the plugin can only reach the domains it lists")
    if len(data) > MAX_PLUGIN_BYTES:
        problems.append("larger than 8 MB")
    if problems:
        sys.exit(f"{path.name}: " + "; ".join(problems))
    return {
        "id": plugin_id,
        "name": manifest["name"],
        "version": manifest["version"],
        "description": manifest.get("description", ""),
        "author": manifest.get("author", ""),
        "url": f"{base_url.rstrip('/')}/{path.name}",
        "sha256": hashlib.sha256(data).hexdigest(),
        "size": len(data),
        "categories": words(manifest.get("categories", ""))[:3],
        "domains": domains,
        "permissions": permissions,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("folder", type=Path, help="folder with the plugins (*.js)")
    parser.add_argument("--base-url", required=True, help="https address the files of the folder are served from")
    parser.add_argument("--name", default="", help="name of the catalog shown in the app")
    parser.add_argument("--homepage", default="", help="optional https link to the catalog's page")
    parser.add_argument("--output", type=Path, default=Path("ayugram-plugins.json"))
    arguments = parser.parse_args()

    if not arguments.base_url.startswith("https://"):
        sys.exit("--base-url must start with https://")
    if arguments.homepage and not arguments.homepage.startswith("https://"):
        sys.exit("--homepage must start with https://")
    files = sorted(arguments.folder.glob("*.js"))
    if not files:
        sys.exit(f"No plugins (*.js) in {arguments.folder}")
    plugins = [describe(path, arguments.base_url) for path in files]
    duplicates = {plugin["id"] for plugin in plugins if [other["id"] for other in plugins].count(plugin["id"]) > 1}
    if duplicates:
        sys.exit("Two plugins share an id: " + ", ".join(sorted(duplicates)))

    index = {"schema": 1, "name": arguments.name, "plugins": plugins}
    if arguments.homepage:
        index["homepage"] = arguments.homepage
    arguments.output.write_text(json.dumps(index, indent=2, ensure_ascii=False) + "\n")
    print(f"{arguments.output}: {len(plugins)} plugins")


if __name__ == "__main__":
    main()
