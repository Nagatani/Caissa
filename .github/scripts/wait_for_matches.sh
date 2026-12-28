#!/usr/bin/env bash
# Waits until nobody is playing on the server, because a deploy ends every match.
# usage: wait_for_matches.sh <url of the server> [longest wait in seconds] [seconds between checks]
#
# Never stops a deploy: it goes on after the longest wait, or when the server does not answer.
set -uo pipefail

url=$1
longest=${2:-1800}
interval=${3:-30}

# Rooms with a match and at least one person present; bots do not mind
playing='[.rooms[] | select(.status == "playing")
  | select(any(.players[]; .presence == "connected" and (.is_bot | not)))] | length'

SECONDS=0
while true; do
  if ! count=$(curl -fsS --max-time 20 "$url/api/rooms" | jq -e "$playing"); then
    echo "Cannot tell whether anybody is playing. Going on."
    exit 0
  fi

  if [ "$count" -eq 0 ]; then
    echo "Nobody is playing."
    exit 0
  fi

  if [ $((SECONDS + interval)) -gt "$longest" ]; then
    echo "::warning::$count matches are still going on after $SECONDS seconds. Going on anyway."
    exit 0
  fi

  echo "$count matches are going on. Waiting."
  sleep "$interval"
done
