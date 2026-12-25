#!/bin/bash
curl -sS -T /home/z/my-project/download/icelive.zip -m 3500 -H "Content-Type: application/octet-stream" "https://pixeldrain.com/api/file/icelive.zip" -o /home/z/my-project/build/pixeldrain_result.json
