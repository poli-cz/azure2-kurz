#!/usr/bin/env python3
"""Lab 10: pošle agentovi dotaz. Přihlašuje se účtem z az login, žádný klíč nepotřebuje.
  export PROJECT_ENDPOINT=https://<resource>.services.ai.azure.com/api/projects/proj-asistent
  python3 dotaz.py s01 "Do kdy mohu vrátit boty?" """
import os
import sys

from azure.ai.projects import AIProjectClient
from azure.identity import DefaultAzureCredential

if len(sys.argv) < 3 or "PROJECT_ENDPOINT" not in os.environ:
    sys.exit(__doc__)

project = AIProjectClient(endpoint=os.environ["PROJECT_ENDPOINT"], credential=DefaultAzureCredential())
openai = project.get_openai_client(agent_name=f"asistent-eshop-{sys.argv[1]}")
konverzace = openai.conversations.create()
odpoved = openai.responses.create(conversation=konverzace.id, input=sys.argv[2])
print(odpoved.output_text)
