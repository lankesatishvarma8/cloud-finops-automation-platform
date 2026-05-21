# Lambda Script: Off-Hours Environment Shutdown & Startup Scheduler
# Targets non-production environments (Dev/Staging) to eliminate 24/7 idle compute spend

import boto3
import logging
import os

# Initialize logging and clients
logger = logging.getLogger()
logger.setLevel(logging.INFO)

ec2_client = boto3.client('ec2')
rds_client = boto3.client('rds')

def lambda_handler(event, context):
    action = event.get('action', '').lower()
    environment = event.get('environment', 'dev')
    
    if action not in ['start', 'stop']:
        logger.error(f"Invalid action: '{action}'. Must be 'start' or 'stop'.")
        return {"status": "error", "message": "Invalid action"}
        
    logger.info(f"Initiating off-hours scheduled '{action}' sequence for '{environment}' environment...")
    
    # ------------------ EC2 SHUTDOWN / STARTUP ------------------
    # Filters out instances with 'always_on' or 'exclude_schedule' tags
    ec2_filters = [
        {'Name': 'tag:environment', 'Values': [environment]},
        {'Name': 'instance-state-name', 'Values': ['running' if action == 'stop' else 'stopped']}
    ]
    
    instances = ec2_client.describe_instances(Filters=ec2_filters)
    instance_ids = []
    
    for reservation in instances['Reservations']:
        for instance in reservation['Instances']:
            # Skip if tagged to stay on
            tags = {t['Key'].lower(): t['Value'].lower() for t in instance.get('Tags', [])}
            if tags.get('always_on') == 'true' or tags.get('exclude_schedule') == 'true':
                logger.info(f"Skipping EC2 Instance {instance['InstanceId']} due to 'always_on' tag.")
                continue
            instance_ids.append(instance['InstanceId'])
            
    if instance_ids:
        if action == 'stop':
            ec2_client.stop_instances(InstanceIds=instance_ids)
            logger.info(f"Stopped EC2 instances: {instance_ids}")
        elif action == 'start':
            ec2_client.start_instances(InstanceIds=instance_ids)
            logger.info(f"Started EC2 instances: {instance_ids}")
    else:
        logger.info(f"No eligible EC2 instances to {action} in '{environment}'.")
        
    # ------------------ RDS AURORA CLUSTER SHUTDOWN / STARTUP ------------------
    # Aurora Serverless scale to 0, but for standard provisioned clusters we can stop/start the cluster
    clusters = rds_client.describe_db_clusters()
    
    for cluster in clusters['DBClusters']:
        cluster_id = cluster['DBClusterIdentifier']
        cluster_tags = rds_client.list_tags_for_resource(ResourceName=cluster['DBClusterArn']).get('TagList', [])
        tags = {t['Key'].lower(): t['Value'].lower() for t in cluster_tags}
        
        # Check environment tag
        if tags.get('environment') != environment:
            continue
            
        # Check bypass tag
        if tags.get('always_on') == 'true' or tags.get('exclude_schedule') == 'true':
            logger.info(f"Skipping RDS Cluster {cluster_id} due to 'always_on' tag.")
            continue
            
        cluster_status = cluster['Status'].lower()
        
        try:
            if action == 'stop' and cluster_status == 'available':
                rds_client.stop_db_cluster(DBClusterIdentifier=cluster_id)
                logger.info(f"Initiated stop for Aurora DB Cluster: {cluster_id}")
            elif action == 'start' and cluster_status == 'stopped':
                rds_client.start_db_cluster(DBClusterIdentifier=cluster_id)
                logger.info(f"Initiated start for Aurora DB Cluster: {cluster_id}")
            else:
                logger.info(f"RDS Cluster {cluster_id} is in status '{cluster_status}', skipping {action}.")
        except Exception as e:
            logger.error(f"Failed to '{action}' DB Cluster '{cluster_id}': {str(e)}")
            
    return {
        "status": "success",
        "action": action,
        "environment": environment,
        "affected_ec2": instance_ids
    }
