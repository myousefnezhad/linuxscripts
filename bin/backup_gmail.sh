LOG_FILE_FORMAT=$(date +%Y.%m.yousefnejad.txt)
LOG_PATH="/THOR1/logs/$LOG_FILE_FORMAT"
echo $(date +%Y/%m/%d_%a_%H:%M:%S)  START >> "$LOG_PATH"
rclone -v sync /THOR1/Documents/myDocs gmail:/Datageddon/myDocs | logger
rclone -v sync /THOR1/Documents/Topics gmail:/Datageddon/Topics | logger
rclone -v sync /THOR1/Backups         gmail:/Database.Backups
echo $(date +%Y/%m/%d_%a_%H:%M:%S)  END >> "$LOG_PATH"

