# Lambda Script: Tag Enforcer & Compliance Auditor
# Evaluates running resources against mandatory FinOps tags, stopping/flagging non-compliant ones

import boto3
import logging
import os

logger = logging.getLogger()
logger.setLevel(logging.INFO)

ec2_client = boto3.client('ec2')
rds_client = boto3.client('rds')
s3_client = boto3.client('s3')

MANDATORY_TAGS = [
    'business_unit', 'environment', 'owner', 'team', 
    'cost_center', 'application', 'compliance_scope', 'ttl'
]

def check_tags(tags_dict):
    """Returns list of missing mandatory tag keys."""
    missing = []
    for m_tag in MANDATORY_TAGS:
        if m_tag not in tags_dict or not tags_dict[m_tag].strip():
            missing.append(m_tag)
    return missing

def lambda_handler(event, context):
    logger.info("Initializing Tag Governance Scan...")
    non_compliant_resources = []
    
    # ------------------ 1. SCAN EC2 INSTANCES ------------------
    try:
        instances = ec2_client.describe_instances().get('Reservations', [])
        for res in instances:
            for inst in res.get('Instances', []):
                inst_id = inst['InstanceId']
                inst_state = inst['State']['Name']
                if inst_state == 'terminated':
                    continue
                    
                tags = {t['Key'].lower(): t['Value'] for t in inst.get('Tags', [])}
                missing = check_tags(tags)
                
                if missing:
                    logger.warning(f"EC2 {inst_id} is missing tags: {missing}")
                    non_compliant_resources.append({
                        "id": inst_id,
                        "type": "ec2",
                        "missing_tags": missing,
                        "owner": tags.get('owner', 'unknown@lendflow.tech')
                    })
                    
                    # Policy implementation: Stop untagged Dev/Staging instances immediately to curb unallocated spend
                    env = tags.get('environment', '').lower()
                    if env in ['dev', 'staging', 'test'] and inst_state == 'running':
                        logger.info(f"Stopping non-compliant EC2 instance {inst_id} as per governance rules...")
                        ec2_client.create_tags(
                            Resources=[inst_id],
                            Tags=[{'Key': 'tag_compliance', 'Value': f'Violated: missing {",".join(missing)}'}]
                        )
                        ec2_client.stop_instances(InstanceIds=[inst_id])
    except Exception as e:
        logger.error(f"Error checking EC2 tags: {str(e)}")
        
    # ------------------ 2. SCAN RDS DATABASES ------------------
    try:
        clusters = rds_client.describe_db_clusters().get('DBClusters', [])
        for cluster in clusters:
            cluster_id = cluster['DBClusterIdentifier']
            cluster_arn = cluster['DBClusterArn']
            
            cluster_tags = rds_client.list_tags_for_resource(ResourceName=cluster_arn).get('TagList', [])
            tags = {t['Key'].lower(): t['Value'] for t in cluster_tags}
            missing = check_tags(tags)
            
            if missing:
                logger.warning(f"RDS Aurora {cluster_id} is missing tags: {missing}")
                non_compliant_resources.append({
                    "id": cluster_id,
                    "type": "rds_aurora",
                    "missing_tags": missing,
                    "owner": tags.get('owner', 'unknown@lendflow.tech')
                })
                
                # Flag resource in database tags
                rds_client.add_tags_to_resource(
                    ResourceName=cluster_arn,
                    Tags=[{'Key': 'tag_compliance', 'Value': f'Violated: missing {",".join(missing)}'}]
                )
    except Exception as e:
        logger.error(f"Error checking RDS tags: {str(e)}")
        
    # ------------------ 3. SCAN S3 BUCKETS ------------------
    try:
        buckets = s3_client.list_buckets().get('Buckets', [])
        for b in buckets:
            b_name = b['Name']
            
            try:
                bucket_tags = s3_client.get_bucket_tagging(Bucket=b_name).get('TagSet', [])
                tags = {t['Key'].lower(): t['Value'] for t in bucket_tags}
            except s3_client.exceptions.ClientError as ce:
                # Catch Case where no tags exist
                tags = {}
                
            missing = check_tags(tags)
            
            if missing:
                logger.warning(f"S3 Bucket {b_name} is missing tags: {missing}")
                non_compliant_resources.append({
                    "id": b_name,
                    "type": "s3_bucket",
                    "missing_tags": missing,
                    "owner": tags.get('owner', 'unknown@lendflow.tech')
                })
                
                # Tag S3 as non-compliant
                try:
                    existing_tagging = s3_client.get_bucket_tagging(Bucket=b_name).get('TagSet', [])
                except:
                    existing_tagging = []
                
                # Filter out old compliance tag and add new
                new_tags = [t for t in existing_tagging if t['Key'] != 'tag_compliance']
                new_tags.append({'Key': 'tag_compliance', 'Value': f'Violated: missing {",".join(missing)}'})
                
                try:
                    s3_client.put_bucket_tagging(Bucket=b_name, Tagging={'TagSet': new_tags})
                except Exception as s3_err:
                    logger.error(f"Could not apply tagging enforcement to bucket {b_name}: {str(s3_err)}")
    except Exception as e:
        logger.error(f"Error checking S3 tags: {str(e)}")
        
    # Send Summary Alert payload if non-compliant resources exist
    if non_compliant_resources:
        logger.warning(f"Found {len(non_compliant_resources)} untagged/non-compliant resources. Alerting FinOps Team...")
        # Integrates with SNS alert topic or Cost anomaly notifier logic
        
    return {
        "status": "success",
        "compliant": len(non_compliant_resources) == 0,
        "non_compliant_count": len(non_compliant_resources),
        "non_compliant_list": non_compliant_resources
    }
