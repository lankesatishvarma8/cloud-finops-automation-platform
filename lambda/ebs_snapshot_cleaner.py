# Lambda Script: EBS Volume & Orphaned Snapshot Cleaner
# Reclaims storage cost by automating deletions of abandoned EBS disks and old backups

import boto3
import logging
from datetime import datetime, timedelta, timezone

logger = logging.getLogger()
logger.setLevel(logging.INFO)

ec2_client = boto3.client('ec2')

def lambda_handler(event, context):
    logger.info("Starting EBS and Snapshot cleanup process...")
    
    # Retention limit for snapshots (14 days)
    retention_days = 14
    cutoff_date = datetime.now(timezone.utc) - timedelta(days=retention_days)
    
    deleted_volumes = []
    deleted_snapshots = []
    
    # ------------------ 1. CLEANUP UNATTACHED EBS VOLUMES ------------------
    try:
        volumes = ec2_client.describe_volumes(
            Filters=[{'Name': 'status', 'Values': ['available']}]
        ).get('Volumes', [])
        
        logger.info(f"Found {len(volumes)} unattached EBS volumes in 'available' state.")
        
        for vol in volumes:
            vol_id = vol['VolumeId']
            # Skip if tagged to preserve
            tags = {t['Key'].lower(): t['Value'].lower() for t in vol.get('Tags', [])}
            if tags.get('preserve_volume') == 'true' or tags.get('compliance_hold') == 'true':
                logger.info(f"Skipping volume {vol_id} due to compliance/preserve tag.")
                continue
                
            logger.info(f"Deleting unattached EBS volume: {vol_id} ({vol['Size']} GB)")
            ec2_client.delete_volume(VolumeId=vol_id)
            deleted_volumes.append(vol_id)
    except Exception as e:
        logger.error(f"Error scanning/deleting EBS volumes: {str(e)}")
        
    # ------------------ 2. CLEANUP ORPHANED SNAPSHOTS ------------------
    try:
        # Get active AMIs to avoid deleting snapshots belonging to system images
        images = ec2_client.describe_images(Owners=['self']).get('Images', [])
        active_ami_snapshots = set()
        for img in images:
            for bdm in img.get('BlockDeviceMappings', []):
                if 'Ebs' in bdm and 'SnapshotId' in bdm['Ebs']:
                    active_ami_snapshots.add(bdm['Ebs']['SnapshotId'])
                    
        # Describe all snapshots owned by self
        snapshots = ec2_client.describe_snapshots(OwnerIds=['self']).get('Snapshots', [])
        logger.info(f"Found {len(snapshots)} total snapshots owned by this account.")
        
        # Describe active volumes to see if snapshot source volume still exists
        active_volumes = {v['VolumeId'] for v in ec2_client.describe_volumes().get('Volumes', [])}
        
        for snap in snapshots:
            snap_id = snap['SnapshotId']
            snap_time = snap['StartTime']
            volume_id = snap.get('VolumeId')
            
            # Skip if snapshot is younger than 14 days
            if snap_time > cutoff_date:
                continue
                
            # Skip if snapshot is part of an active AMI
            if snap_id in active_ami_snapshots:
                logger.info(f"Skipping Snapshot {snap_id} - Associated with active AMI.")
                continue
                
            # Skip if tagged to preserve
            snap_tags = {t['Key'].lower(): t['Value'].lower() for t in snap.get('Tags', [])}
            if snap_tags.get('compliance_hold') == 'true' or snap_tags.get('retain_forever') == 'true':
                logger.info(f"Skipping Snapshot {snap_id} due to compliance/retain tag.")
                continue
                
            # Orphan check: Parent volume doesn't exist OR volume exists but snapshot is over retention limit
            is_orphan = volume_id not in active_volumes
            
            if is_orphan:
                logger.info(f"Deleting orphaned snapshot {snap_id} created on {snap_time.strftime('%Y-%m-%d')} (Parent Volume {volume_id} is deleted)")
                ec2_client.delete_snapshot(SnapshotId=snap_id)
                deleted_snapshots.append(snap_id)
    except Exception as e:
        logger.error(f"Error scanning/deleting snapshots: {str(e)}")
        
    return {
        "status": "success",
        "deleted_volumes_count": len(deleted_volumes),
        "deleted_volumes": deleted_volumes,
        "deleted_snapshots_count": len(deleted_snapshots),
        "deleted_snapshots": deleted_snapshots
    }
