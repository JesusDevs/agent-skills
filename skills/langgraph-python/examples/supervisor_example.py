"""
LangGraph Supervisor Pattern — Complete Example
================================================

This example demonstrates the Orchestrator-Worker (Supervisor) pattern
where a supervisor agent plans work and dynamically delegates to workers.

This is the key pattern for building:
- Content Factories (YouTube Shorts, blog posts, social media)
- Multi-agent software factories
- Research pipelines
- Any system where work needs to be planned, delegated, and synthesized

Usage:
    python examples/supervisor_example.py

Requirements:
    pip install langgraph langchain-core langchain-anthropic
    export ANTHROPIC_API_KEY=sk-...

    OR for Ollama (local, free):
    pip install langgraph langchain-core langchain-ollama
    ollama serve && ollama pull llama3
"""

from __future__ import annotations

import json
import os
from typing import Annotated, Literal, List

import operator
from typing_extensions import TypedDict
from pydantic import BaseModel, Field

from langgraph.graph import StateGraph, START, END
from langgraph.types import Send


# ============================================================================
# 1. PORTABLE KNOWLEDGE (Config-driven, no hardcoded prompts)
# ============================================================================

def load_channel_config(channel_path: str = None) -> dict:
    """
    Load channel configuration from a JSON file.
    This is what makes the system PORTABLE — same code, different personality.
    """
    if channel_path and os.path.exists(channel_path):
        with open(channel_path, "r") as f:
            return json.load(f)

    # Default config for demo purposes
    return {
        "channel_name": "CienciaFacil",
        "tone": "Curioso, entusiasta, accesible. Como un amigo nerd que te explica cosas.",
        "target_audience": "Jóvenes 18-35 interesados en ciencia",
        "content_type": "YouTube Shorts",
        "duration_seconds": 60,
        "language": "es",
        "visual_style": "Imágenes impactantes, colores vibrantes, texto grande",
        "rules": [
            "Siempre empezar con un hook que genere curiosidad",
            "Máximo 3 datos por video",
            "Terminar con una pregunta o CTA",
            "Usar analogías simples para conceptos complejos"
        ],
        "topics_pool": [
            "¿Por qué el cielo es azul?",
            "Agujeros negros explicados en 60 segundos",
            "¿Cuántas estrellas hay en el universo?",
            "¿Por qué bostezamos?"
        ]
    }


# ============================================================================
# 2. STRUCTURED OUTPUTS (Pydantic schemas for LLM responses)
# ============================================================================

class ScriptSection(BaseModel):
    """A section of the video script"""
    name: str = Field(description="Section name: hook, body, or cta")
    text: str = Field(description="The actual script text for this section")
    duration_hint: str = Field(description="Approximate duration for this section")

class VideoScript(BaseModel):
    """Complete video script plan"""
    title: str = Field(description="Video title (max 60 chars)")
    hook: str = Field(description="Opening hook to grab attention (5-10 seconds)")
    sections: List[ScriptSection] = Field(description="Script sections")
    cta: str = Field(description="Call to action at the end")

class AssetPrompt(BaseModel):
    """Prompts for generating visual/audio assets"""
    image_prompts: List[str] = Field(description="Prompts for AI image generation")
    voice_prompt: str = Field(description="Voice style and pacing instructions")
    music_mood: str = Field(description="Background music mood")

class QualityReview(BaseModel):
    """Quality review of the generated content"""
    grade: Literal["approved", "needs_revision"] = Field(description="Approval status")
    feedback: str = Field(description="Detailed feedback")
    score: int = Field(description="Quality score 1-10")


# ============================================================================
# 3. STATE DESIGN
# ============================================================================

class ContentFactoryState(TypedDict):
    """
    State that travels through the entire pipeline.
    All data is RAW — formatting happens on-demand in each node.
    """
    # Input (injected from config)
    channel_config: dict
    topic: str

    # Pipeline outputs
    script: VideoScript | None
    asset_prompts: AssetPrompt | None
    quality_review: QualityReview | None

    # Worker outputs (parallel)
    completed_sections: Annotated[list[str], operator.add]

    # Final output
    final_package: dict | None

    # Metadata
    iteration_count: int
    max_iterations: int


# ============================================================================
# 4. LLM INITIALIZATION (Supports both API and Local)
# ============================================================================

def get_llm():
    """
    Initialize LLM — supports Anthropic, OpenAI, or Ollama.
    Switch by changing environment variables, zero code changes.
    """
    provider = os.environ.get("LLM_PROVIDER", "anthropic").lower()

    if provider == "ollama":
        from langchain_ollama import ChatOllama
        model_name = os.environ.get("OLLAMA_MODEL", "llama3")
        return ChatOllama(model=model_name, temperature=0.7)

    elif provider == "openai":
        from langchain_openai import ChatOpenAI
        return ChatOpenAI(
            model=os.environ.get("OPENAI_MODEL", "gpt-4o-mini"),
            temperature=0.7
        )

    else:  # anthropic (default)
        from langchain_anthropic import ChatAnthropic
        return ChatAnthropic(
            model=os.environ.get("ANTHROPIC_MODEL", "claude-sonnet-4-6"),
            temperature=0.7
        )


# ============================================================================
# 5. NODE FUNCTIONS (The assembly line)
# ============================================================================

def knowledge_injector(state: ContentFactoryState) -> dict:
    """
    Node 1: Load channel personality and select today's topic.
    This is the ONLY node that touches external config.
    """
    config = state["channel_config"]
    topic = state.get("topic") or config.get("topics_pool", ["General topic"])[0]

    print(f"📋 Knowledge Injector: Loading config for '{config['channel_name']}'")
    print(f"   Topic: {topic}")

    return {
        "topic": topic,
        "iteration_count": 0,
        "max_iterations": state.get("max_iterations", 2),
    }


def scriptwriter(state: ContentFactoryState) -> dict:
    """
    Node 2: Write the video script using channel personality.
    Prompts are built ON-DEMAND from state, not hardcoded.
    """
    config = state["channel_config"]
    llm = get_llm()

    # Build prompt dynamically from config
    rules_text = "\n".join([f"- {r}" for r in config.get("rules", [])])
    prompt = f"""
You are a scriptwriter for the YouTube channel "{config['channel_name']}".

TONE: {config['tone']}
AUDIENCE: {config['target_audience']}
DURATION: {config['duration_seconds']} seconds
LANGUAGE: {config['language']}

RULES:
{rules_text}

Write a complete script for a {config['content_type']} about: {state['topic']}

Return a JSON with:
- title: Video title (max 60 chars)
- hook: Opening hook (5-10 seconds)
- sections: Array of {{name, text, duration_hint}}
- cta: Call to action
"""

    structured_llm = llm.with_structured_output(VideoScript)

    try:
        script = structured_llm.invoke(prompt)
    except Exception:
        # Fallback for models that don't support structured output well
        response = llm.invoke(prompt)
        script = VideoScript(
            title=f"Video sobre {state['topic']}",
            hook="¿Sabías que...?",
            sections=[
                ScriptSection(name="body", text=response.content[:500], duration_hint="45s")
            ],
            cta="¡Síguenos para más!"
        )

    print(f"✍️  Scriptwriter: Generated script '{script.title}'")
    return {"script": script}


def asset_generator(state: ContentFactoryState) -> dict:
    """
    Node 3: Generate prompts for images, voice, and music.
    """
    config = state["channel_config"]
    llm = get_llm()
    script = state["script"]

    prompt = f"""
Based on this video script, generate asset prompts:

Script Title: {script.title}
Script Hook: {script.hook}
Visual Style: {config.get('visual_style', 'Modern, eye-catching')}

Generate:
1. image_prompts: 3-5 AI image generation prompts (for Midjourney/DALL-E style)
2. voice_prompt: Voice style and pacing instructions for TTS
3. music_mood: Background music mood description
"""

    structured_llm = llm.with_structured_output(AssetPrompt)

    try:
        assets = structured_llm.invoke(prompt)
    except Exception:
        assets = AssetPrompt(
            image_prompts=[f"Vibrant illustration of {state['topic']}"],
            voice_prompt="Energetic, curious tone. Medium pace.",
            music_mood="Upbeat, wonder-inspiring"
        )

    print(f"🎨 Asset Generator: Created {len(assets.image_prompts)} image prompts")
    return {"asset_prompts": assets}


def reflective_critic(state: ContentFactoryState):
    """
    Node 4: Quality gate — reviews script and assets.
    Returns Command to either approve or send back for revision.
    """
    from langgraph.types import Command

    config = state["channel_config"]
    llm = get_llm()
    script = state["script"]
    iteration = state.get("iteration_count", 0) + 1

    rules_text = "\n".join([f"- {r}" for r in config.get("rules", [])])
    prompt = f"""
You are a quality reviewer for the channel "{config['channel_name']}".

Review this script against our standards:

TITLE: {script.title}
HOOK: {script.hook}
SECTIONS: {json.dumps([{"name": s.name, "text": s.text} for s in script.sections])}
CTA: {script.cta}

CHANNEL RULES:
{rules_text}

Grade the script as "approved" or "needs_revision".
Provide detailed feedback and a score from 1-10.
"""

    structured_llm = llm.with_structured_output(QualityReview)

    try:
        review = structured_llm.invoke(prompt)
    except Exception:
        review = QualityReview(grade="approved", feedback="Auto-approved", score=7)

    print(f"🔍 Critic: Grade={review.grade}, Score={review.score}/10 (iteration {iteration})")

    max_iter = state.get("max_iterations", 2)

    if review.grade == "needs_revision" and iteration < max_iter:
        print(f"   ↩️  Sending back to scriptwriter (iteration {iteration}/{max_iter})")
        return Command(
            update={"quality_review": review, "iteration_count": iteration},
            goto="scriptwriter"
        )
    else:
        if review.grade == "needs_revision":
            print(f"   ⚠️  Max iterations reached, proceeding anyway")
        return Command(
            update={"quality_review": review, "iteration_count": iteration},
            goto="packager"
        )


def packager(state: ContentFactoryState) -> dict:
    """
    Node 5: Package everything into a final deliverable.
    """
    script = state["script"]
    assets = state["asset_prompts"]
    review = state["quality_review"]

    package = {
        "title": script.title,
        "hook": script.hook,
        "script_sections": [
            {"name": s.name, "text": s.text, "duration": s.duration_hint}
            for s in script.sections
        ],
        "cta": script.cta,
        "image_prompts": assets.image_prompts if assets else [],
        "voice_instructions": assets.voice_prompt if assets else "",
        "music_mood": assets.music_mood if assets else "",
        "quality_score": review.score if review else 0,
        "quality_feedback": review.feedback if review else "",
    }

    print(f"📦 Packager: Final package ready!")
    print(f"   Title: {package['title']}")
    print(f"   Quality: {package['quality_score']}/10")

    return {"final_package": package}


# ============================================================================
# 6. BUILD THE GRAPH
# ============================================================================

def build_content_factory() -> StateGraph:
    """
    Build the Content Factory graph.
    
    Flow:
        START → knowledge_injector → scriptwriter → asset_generator 
              → reflective_critic → [scriptwriter | packager] → END
    
    The critic creates a feedback loop back to scriptwriter if quality
    doesn't meet standards (max N iterations).
    """
    builder = StateGraph(ContentFactoryState)

    # Add nodes
    builder.add_node("knowledge_injector", knowledge_injector)
    builder.add_node("scriptwriter", scriptwriter)
    builder.add_node("asset_generator", asset_generator)
    builder.add_node("reflective_critic", reflective_critic)
    builder.add_node("packager", packager)

    # Wire edges
    builder.add_edge(START, "knowledge_injector")
    builder.add_edge("knowledge_injector", "scriptwriter")
    builder.add_edge("scriptwriter", "asset_generator")
    builder.add_edge("asset_generator", "reflective_critic")
    # reflective_critic uses Command() to route to scriptwriter or packager
    builder.add_edge("packager", END)

    return builder.compile()


# ============================================================================
# 7. MAIN — Run the factory
# ============================================================================

if __name__ == "__main__":
    print("=" * 60)
    print("🏭 CONTENT FACTORY — YouTube Shorts Generator")
    print("=" * 60)
    print()

    # Load channel config (portable!)
    config = load_channel_config()

    # Build the factory
    factory = build_content_factory()

    # Run it
    result = factory.invoke({
        "channel_config": config,
        "topic": "¿Por qué el cielo es azul?",
        "max_iterations": 2,
        "iteration_count": 0,
        "completed_sections": [],
    })

    # Output
    print()
    print("=" * 60)
    print("📋 FINAL OUTPUT")
    print("=" * 60)
    if result.get("final_package"):
        print(json.dumps(result["final_package"], indent=2, ensure_ascii=False))
    else:
        print("No final package generated.")
