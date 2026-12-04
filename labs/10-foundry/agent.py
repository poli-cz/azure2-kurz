#!/usr/bin/env python3
"""Lab 10: založí (nebo přidá novou verzi) agenta podpory se znalostí reklamačního řádu.
  export PROJECT_ENDPOINT=https://<resource>.services.ai.azure.com/api/projects/proj-asistent
  python3 agent.py s01 [jméno nasazení modelu]"""
import os
import pathlib
import sys

from azure.ai.projects import AIProjectClient
from azure.ai.projects.models import FileSearchTool, PromptAgentDefinition
from azure.identity import DefaultAzureCredential

if len(sys.argv) < 2 or "PROJECT_ENDPOINT" not in os.environ:
    sys.exit(__doc__)
jmeno = f"asistent-eshop-{sys.argv[1]}"
model = sys.argv[2] if len(sys.argv) > 2 else "gpt-6-luna-dz"

project = AIProjectClient(endpoint=os.environ["PROJECT_ENDPOINT"], credential=DefaultAzureCredential())
openai = project.get_openai_client()

znalosti = openai.vector_stores.create(name=f"reklamacni-rad-{sys.argv[1]}")
with open(pathlib.Path(__file__).parent / "reklamacni-rad.md", "rb") as soubor:
    openai.vector_stores.files.upload_and_poll(vector_store_id=znalosti.id, file=soubor)

agent = project.agents.create_version(
    agent_name=jmeno,
    definition=PromptAgentDefinition(
        model=model,
        instructions=(
            "Jsi asistent podpory e-shopu AcmeSoft. Odpovídej česky, stručně a jen podle reklamačního řádu. "
            "Když v něm odpověď není, odkaž zákazníka na podpora@acmesoft.example. Slevy ani vrácení peněz neslibuj."
        ),
        tools=[FileSearchTool(vector_store_ids=[znalosti.id])],
    ),
)
print(f"Hotovo: {agent.name}, verze {agent.version}")
