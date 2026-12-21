#!/usr/bin/env bash

for f in *.png(N); do
  hash=$(shasum -a 256 "$f" | awk '{print $1}')
  [[ "$f" == "$hash.png" ]] && continue
  mv -n -- "$f" "$hash.png"
done
