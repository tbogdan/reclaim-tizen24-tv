#!/bin/bash
Repoinfo=$(cat /etc/info.ini |grep "Build=" | cut -d "=" -f2 | cut -d";" -f1)
REPO=${Repoinfo%*;*}
Modelinfo=$(cat /etc/info.ini |grep "Model=" | cut -d "=" -f2 | cut -d";" -f1)
MODEL=${Modelinfo%*;*}
echo "__${REPO}__${MODEL}" > /proc/target_version
