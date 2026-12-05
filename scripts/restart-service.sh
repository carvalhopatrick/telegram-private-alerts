systemctl restart telegram-alerts.service
echo $(systemctl status telegram-alerts.service --no-pager -n 10)
