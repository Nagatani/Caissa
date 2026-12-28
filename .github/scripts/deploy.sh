#!/usr/bin/env bash
# Deploys an image to Fly.io, and goes back to the running version when that fails. There is
# only one machine, so the site would stay down otherwise.
# usage: deploy.sh <app> <image>
#
# Fails whenever the new image is not running afterwards, also after going back.
set -uo pipefail

app=$1
image=$2
config=$(mktemp -d)/fly.json

# Both can be the reason of a failure: the image, and the settings in fly.toml
previous=$(flyctl releases --app "$app" --image --json |
  jq -er 'map(select(.Status == "complete"))[0].ImageRef') || previous=
flyctl config show --app "$app" > "$config" && jq -e .app "$config" > /dev/null || previous=

if [ -n "$previous" ]; then
  echo "Running now: $previous"
else
  echo "::warning::Cannot tell what is running now, so a failed deploy will not be undone."
fi

if flyctl deploy --app "$app" --image "$image"; then
  exit 0
fi

if [ -z "$previous" ]; then
  echo "::error::The deploy failed, and nothing is known to go back to. The site may be down."
  exit 1
fi

for attempt in 1 2; do
  echo "The deploy failed. Going back to $previous (attempt $attempt)."
  if flyctl deploy --app "$app" --image "$previous" --config "$config"; then
    echo "::error::The deploy failed. The site is back on the previous version, $previous"
    exit 1
  fi
done

echo "::error::The deploy failed, and so did going back to $previous. The site may be down."
exit 1
