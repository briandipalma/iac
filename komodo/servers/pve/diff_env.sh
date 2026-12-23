#! /bin/bash

tag=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/moghtech/komodo/releases/latest | sed 's#.*/tag/##')

git diff --no-index --color-words <(curl -fsSL "https://raw.githubusercontent.com/moghtech/komodo/${tag}/compose/core.env") core.env
git diff --no-index --color-words <(curl -fsSL "https://raw.githubusercontent.com/moghtech/komodo/${tag}/compose/periphery.env") periphery.env
