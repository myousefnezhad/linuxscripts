LOG_FILE_FORMAT=$(date +%Y.%m.uoa.txt)
LOG_PATH="/THOR1/logs/$LOG_FILE_FORMAT"
echo $(date +%Y/%m/%d_%a_%H:%M:%S)  START >> "$LOG_PATH"
rclone -v sync /THOR1/Datasets.bak     lbm:/Datasets.bak
echo $(date +%Y/%m/%d_%a_%H:%M:%S)  END >> "$LOG_PATH"
