# Lambda Script: Cost Anomaly Notifier
# Listens to AWS SNS Cost Anomaly Alerts, formats a detailed payload, and posts directly to Slack

import json
import urllib.request
import logging
import os

logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Fetch Slack webhook from environment variables
SLACK_WEBHOOK_URL = os.environ.get('SLACK_WEBHOOK_URL', 'YOUR_SLACK_WEBHOOK_URL')

def lambda_handler(event, context):
    logger.info("Cost Anomaly notification triggered...")
    
    # Process SNS messages
    for record in event.get('Records', []):
        sns_message = record.get('Sns', {}).get('Message', '')
        
        if not sns_message:
            continue
            
        logger.info(f"Received raw SNS message: {sns_message}")
        
        try:
            # Parse AWS Cost Anomaly event
            anomaly_data = json.loads(sns_message)
            
            # Extract relevant fields (AWS Cost Anomaly returns rich details)
            anomalies = anomaly_data.get('anomalies', [])
            
            for anomaly in anomalies:
                anomaly_id = anomaly.get('anomalyId', 'N/A')
                start_time = anomaly.get('anomalyStartDate', 'N/A')
                impact = anomaly.get('impact', {})
                total_cost = impact.get('maxImpactAmount', 0.0)
                percentage = impact.get('totalActualSpend', 0.0)
                
                # Identify resources/services implicated
                services = [res.get('service', 'Unknown') for res in anomaly.get('rootCauses', [])]
                services_str = ", ".join(list(set(services))) if services else "Unknown Service"
                
                # Construct premium Slack layout
                slack_payload = {
                    "attachments": [
                        {
                            "color": "#FF3B30", # Striking Apple-Red color for high importance
                            "title": "🚨 FINOPS ALERT: AWS Cost Anomaly Detected!",
                            "text": f"LendFlow Cost Governance engine has intercepted an unusual spending spike in *{os.environ.get('AWS_REGION', 'ap-south-1')}*.",
                            "fields": [
                                {
                                    "title": "Implicated AWS Service(s)",
                                    "value": f"`{services_str}`",
                                    "short": True
                                },
                                {
                                    "title": "Anomaly Daily Impact",
                                    "value": f"*${total_cost:,.2f}*",
                                    "short": True
                                },
                                {
                                    "title": "Detected Start Time",
                                    "value": f"{start_time}",
                                    "short": True
                                },
                                {
                                    "title": "Anomaly Identification ID",
                                    "value": f"`{anomaly_id[:8]}...`",
                                    "short": True
                                }
                            ],
                            "footer": "LendFlow FinOps Automation Platform",
                            "footer_icon": "https://img.icons8.com/color/48/000000/cloud.png"
                        }
                    ]
                }
                
                # Dispatch HTTP request to Slack webhook
                req = urllib.request.Request(
                    SLACK_WEBHOOK_URL,
                    data=json.dumps(slack_payload).encode('utf-8'),
                    headers={'Content-Type': 'application/json'}
                )
                
                with urllib.request.urlopen(req) as response:
                    logger.info(f"Slack notification sent successfully. Response code: {response.getcode()}")
                    
        except Exception as e:
            logger.error(f"Failed to process SNS cost anomaly alert: {str(e)}")
            
            # Send fallback generic text if JSON parsing fails
            try:
                fallback_payload = {
                    "text": f"⚠️ *LendFlow FinOps Budget Alert:* An active cost notification has been dispatched to SNS. Raw event: ```{sns_message[:300]}...```"
                }
                req = urllib.request.Request(
                    SLACK_WEBHOOK_URL,
                    data=json.dumps(fallback_payload).encode('utf-8'),
                    headers={'Content-Type': 'application/json'}
                )
                urllib.request.urlopen(req)
            except Exception as inner_err:
                logger.error(f"Fallback Slack notification failed: {str(inner_err)}")
                
    return {"status": "completed"}
