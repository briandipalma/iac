#! /bin/bash

docker compose -f mongo.compose.yaml --env-file core.env --env-file periphery.env pull
docker compose -f mongo.compose.yaml --env-file core.env --env-file periphery.env up -d
