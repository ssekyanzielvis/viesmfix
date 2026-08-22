import logging

logger = logging.getLogger(__name__)

class NotificationService:
    @staticmethod
    async def send_support_email(ticket: dict):
        """
        Simulates sending an email notification to the support team.
        In a real application, this would use a service like SendGrid or AWS SES.
        """
        logger.info(f"\n{'='*50}\n[EMAIL NOTIFICATION SENT]\nTo: support@viesmfix.com\nSubject: New Ticket - {ticket.get('subject')}\nPriority: {ticket.get('priority')}\nCategory: {ticket.get('category')}\nMessage: {ticket.get('message')}\n{'='*50}")

    @staticmethod
    async def send_slack_webhook(ticket: dict):
        """
        Simulates sending a Slack or Discord webhook notification.
        In a real application, this would use httpx.post(WEBHOOK_URL).
        """
        logger.info(f"\n{'='*50}\n[SLACK WEBHOOK SENT]\nChannel: #support-alerts\nPayload: *New {ticket.get('priority')} Ticket!* - {ticket.get('subject')}\nSentiment Analysis: {ticket.get('ai_sentiment')}\n{'='*50}")
