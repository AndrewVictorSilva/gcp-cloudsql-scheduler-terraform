"""
Cloud Function to start/stop Cloud SQL instances on a schedule.

This function is triggered by Cloud Pub/Sub messages and uses the
Google Cloud SQL Admin API to start or stop instances.

Deploy with:
    gcloud functions deploy start-or-stop-cloud-sql-instance \
        --gen2 \
        --runtime=python312 \
        --region=us-west2 \
        --source=. \
        --entry-point=process_pubsub \
        --trigger-topic=InstanceMgmt \
        --service-account=YOUR_SERVICE_ACCOUNT@YOUR_PROJECT.iam.gserviceaccount.com
"""

import base64
import json
import logging
from typing import Dict, Any

from googleapiclient import discovery
from googleapiclient.errors import HttpError
from google.auth import default
import functions_framework

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


@functions_framework.cloud_event
def process_pubsub(cloud_event):
    """
    Cloud Function entry point triggered by Pub/Sub.
    
    Expected message format:
    {
        "instance": "your-instance-name",
        "project": "your-project-id",
        "action": "start" or "stop"
    }
    
    Args:
        cloud_event: CloudEvent object containing the Pub/Sub message
    """
    try:
        # Decode the Pub/Sub message
        pubsub_message = base64.b64decode(cloud_event.data["message"]["data"]).decode()
        message_data = json.loads(pubsub_message)
        
        logger.info(f"Received message: {message_data}")
        
        # Extract parameters
        instance_name = message_data.get("instance")
        project_id = message_data.get("project")
        action = message_data.get("action", "").lower()
        
        # Validate required fields
        if not all([instance_name, project_id, action]):
            raise ValueError("Missing required fields: instance, project, or action")
        
        if action not in ["start", "stop"]:
            raise ValueError(f"Invalid action: {action}. Must be 'start' or 'stop'")
        
        # Process the request
        result = manage_instance(project_id, instance_name, action)
        
        logger.info(f"Successfully triggered {action} for instance {instance_name}")
        logger.info(f"Operation: {result}")
        
    except json.JSONDecodeError as e:
        logger.error(f"Failed to parse message data: {e}")
        raise
    except ValueError as e:
        logger.error(f"Validation error: {e}")
        raise
    except Exception as e:
        logger.error(f"Unexpected error: {e}")
        raise


def manage_instance(project_id: str, instance_name: str, action: str) -> Dict[str, Any]:
    """
    Start or stop a Cloud SQL instance.
    
    Args:
        project_id: GCP project ID
        instance_name: Name of the Cloud SQL instance
        action: Either 'start' or 'stop'
    
    Returns:
        Operation details from the API
    """
    # Get default credentials
    credentials, _ = default()
    
    # Create SQL Admin API client
    service = discovery.build('sqladmin', 'v1beta4', credentials=credentials)
    
    # Determine activation policy based on action
    if action == "start":
        activation_policy = "ALWAYS"
        logger.info(f"Starting instance {instance_name} in project {project_id}")
    else:  # stop
        activation_policy = "NEVER"
        logger.info(f"Stopping instance {instance_name} in project {project_id}")
    
    try:
        # Create the update request body
        request_body = {
            "settings": {
                "activationPolicy": activation_policy
            }
        }
        
        # Execute the patch operation
        request = service.instances().patch(
            project=project_id,
            instance=instance_name,
            body=request_body
        )
        
        operation = request.execute()
        
        return {
            "name": operation.get("name"),
            "operation_type": operation.get("operationType"),
            "status": operation.get("status"),
            "target_link": operation.get("targetLink")
        }
        
    except HttpError as e:
        if e.resp.status == 404:
            logger.error(f"Instance {instance_name} not found in project {project_id}")
        elif e.resp.status == 403:
            logger.error(f"Permission denied. Ensure the service account has Cloud SQL Admin role")
        else:
            logger.error(f"HTTP error occurred: {e}")
        raise
    except Exception as e:
        logger.error(f"Failed to {action} instance: {e}")
        raise


if __name__ == "__main__":
    # For local testing
    print("This function is designed to run as a Cloud Function.")
    print("Deploy it using the gcloud command shown in the docstring.")