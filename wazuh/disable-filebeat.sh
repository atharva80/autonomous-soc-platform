#!/bin/bash
# Disable Filebeat inside Wazuh container — Vector handles all OpenSearch ingestion
echo "Filebeat disabled — Vector is the log pipeline to OpenSearch"
# Just sleep forever so s6 doesn't restart
exec sleep infinity
