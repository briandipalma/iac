#! /bin/bash

docker compose -f periphery.compose.yaml --env-file periphery.env pull
docker compose -f periphery.compose.yaml --env-file periphery.env up -d
