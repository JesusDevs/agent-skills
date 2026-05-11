---
name: langgraph-python
description: "Comprehensive LangGraph Python skill for building stateful, multi-agent applications with LLMs. Covers Graph API, Functional API, Supervisor pattern, workflows, persistence, streaming, interrupts, memory, and subgraphs."
---

# LangGraph Python — Comprehensive Skill

> **Source:** Curated from official LangGraph documentation (docs.langchain.com)
> **Version:** LangGraph v1.x (2026)
> **Auto-install:** Run `scripts/install.sh` to set up dependencies.

---

## Table of Contents

1. [Overview & Core Concepts](#overview--core-concepts)
2. [Installation](#installation)
3. [Graph API](#graph-api)
4. [Functional API](#functional-api)
5. [State Design](#state-design)
6. [Nodes & Edges](#nodes--edges)
7. [Workflow Patterns](#workflow-patterns)
8. [Supervisor / Orchestrator-Worker Pattern](#supervisor--orchestrator-worker-pattern)
9. [Agent Pattern (ReAct Loop)](#agent-pattern-react-loop)
10. [Persistence & Checkpointing](#persistence--checkpointing)
11. [Streaming](#streaming)
12. [Interrupts (Human-in-the-Loop)](#interrupts-human-in-the-loop)
13. [Memory](#memory)
14. [Subgraphs](#subgraphs)
15. [Fault Tolerance & Error Handling](#fault-tolerance--error-handling)
16. [Observability (LangSmith / Langfuse)](#observability)
17. [Docker & Production](#docker--production)
18. [Quick Reference Cheatsheet](#quick-reference-cheatsheet)

---

## Overview & Core Concepts

LangGraph is an **orchestration runtime** for building stateful, multi-actor applications with LLMs. It provides:

- **Durable execution**: Agents that persist through failures and can run for extended periods
- **Human-in-the-loop**: Incorporate human oversight by inspecting/modifying agent state at any point
- **Comprehensive memory**: Short-term working memory + long-term memory across sessions
- **Streaming**: Real-time output from graph execution
- **Subgraphs**: Compose complex systems from smaller graphs

### How LangChain Products Fit Together

| Product | Role |
|---------|------|
| **LangGraph** | Orchestration runtime: durable execution, streaming, HITL, persistence |
| **LangChain** | Agent framework: model/tool abstractions, agent loops |
| **LangSmith** | Platform: tracing, evaluation, prompts, deployment |
| **Deep Agents** | Agent harness: planning, subagents, filesystem tools |

### Three Core Primitives

1. **State**: A shared data structure (TypedDict/Pydantic) — the current snapshot of your application
2. **Nodes**: Functions that encode logic. They receive state, perform computation, return updated state
3. **Edges**: Functions that determine which Node executes next based on current state

---

## Installation

```bash
pip install -U langgraph langchain-core langchain-anthropic langchain-openai
```

Verify:
```python
from langgraph.graph import StateGraph, MessagesState, START, END

def mock_llm(state: MessagesState):
    return {"messages": [{"role": "ai", "content": "hello world"}]}

graph = StateGraph(MessagesState)
graph.add_node(mock_llm)
graph.add_edge(START, "mock_llm")
graph.add_edge("mock_llm", END)
graph = graph.compile()
graph.invoke({"messages": [{"role": "user", "content": "hi!"}]})
```

Enable tracing:
```bash
export LANGSMITH_TRACING=true
```

---

## Graph API

The Graph API defines your agent as a **graph of nodes and edges**.

### StateGraph

```python
from langgraph.graph import StateGraph, START, END
from typing_extensions import TypedDict

class State(TypedDict):
    topic: str
    result: str

def my_node(state: State):
    return {"result": f"Processed {state['topic']}"}

builder = StateGraph(State)
builder.add_node("my_node", my_node)
builder.add_edge(START, "my_node")
builder.add_edge("my_node", END)

graph = builder.compile()
output = graph.invoke({"topic": "hello"})
```

### Compiling Your Graph

After defining state, nodes, and edges, call `.compile()`:

```python
graph = graph_builder.compile(
    checkpointer=memory,           # Optional: for persistence
    interrupt_before=["node_a"],   # Optional: static breakpoints
    interrupt_after=["node_b"],    # Optional: static breakpoints
)
```

### Multiple Schemas (Input/Output/Private)

```python
class InputState(TypedDict):
    user_input: str

class OutputState(TypedDict):
    graph_output: str

class OverallState(TypedDict):
    foo: str
    user_input: str
    graph_output: str

class PrivateState(TypedDict):
    bar: str

def node_1(state: InputState) -> OverallState:
    return {"foo": state["user_input"] + " name"}

def node_2(state: OverallState) -> PrivateState:
    return {"bar": state["foo"] + " is"}

def node_3(state: PrivateState) -> OutputState:
    return {"graph_output": state["bar"] + " Lance"}

builder = StateGraph(
    OverallState,
    input_schema=InputState,
    output_schema=OutputState
)
builder.add_node("node_1", node_1)
builder.add_node("node_2", node_2)
builder.add_node("node_3", node_3)
builder.add_edge(START, "node_1")
builder.add_edge("node_1", "node_2")
builder.add_edge("node_2", "node_3")
builder.add_edge("node_3", END)

graph = builder.compile()
graph.invoke({"user_input": "My"})
# Output: {'graph_output': 'My name is Lance'}
```

---

## Functional API

The Functional API defines your agent as a **single function** using `@entrypoint` and `@task` decorators.

```python
from langgraph.func import entrypoint, task
from langgraph.graph import add_messages
from langchain.messages import SystemMessage, HumanMessage, ToolCall
from langchain_core.messages import BaseMessage

@task
def call_llm(messages: list[BaseMessage]):
    """LLM decides whether to call a tool or not"""
    return model_with_tools.invoke(
        [SystemMessage(content="You are a helpful assistant.")] + messages
    )

@task
def call_tool(tool_call: ToolCall):
    """Performs the tool call"""
    tool = tools_by_name[tool_call["name"]]
    return tool.invoke(tool_call)

@entrypoint()
def agent(messages: list[BaseMessage]):
    model_response = call_llm(messages).result()
    while True:
        if not model_response.tool_calls:
            break
        tool_result_futures = [
            call_tool(tool_call) for tool_call in model_response.tool_calls
        ]
        tool_results = [fut.result() for fut in tool_result_futures]
        messages = add_messages(messages, [model_response, *tool_results])
        model_response = call_llm(messages).result()
    messages = add_messages(messages, model_response)
    return messages
```

---

## State Design

### Reducers

By default, node outputs **overwrite** existing state values. Use **Annotated** types for custom reducers:

```python
from typing import Annotated
from typing_extensions import TypedDict
from operator import add

class State(TypedDict):
    foo: int                              # Default: overwrite
    bar: Annotated[list[str], add]        # Custom: append to list
```

With the `add` reducer, `{"bar": ["bye"]}` appends to the existing list instead of replacing it.

### MessagesState (Built-in)

LangGraph provides a built-in state for message-based workflows:

```python
from langgraph.graph import MessagesState

# Equivalent to:
# class MessagesState(TypedDict):
#     messages: Annotated[list[AnyMessage], add_messages]
```

### Message Serialization

Both formats are supported:
```python
# LangChain objects
{"messages": [HumanMessage(content="message")]}

# Plain dicts
{"messages": [{"type": "human", "content": "message"}]}
```

### State Design Best Practices

1. **Keep state raw** — format prompts on-demand in nodes, not stored in state
2. **Store expensive results** — search results, API responses (avoid re-fetching)
3. **Include execution metadata** — for debugging and recovery
4. **Use None defaults** — for optional fields that may not be populated yet

```python
class EmailAgentState(TypedDict):
    email_content: str
    sender_email: str
    classification: EmailClassification | None
    search_results: list[str] | None
    draft_response: str | None
```

---

## Nodes & Edges

### Normal Edges (Fixed transitions)

```python
builder.add_edge(START, "node_a")
builder.add_edge("node_a", "node_b")
builder.add_edge("node_b", END)
```

### Conditional Edges (Dynamic routing)

```python
def route_decision(state: State):
    if state["decision"] == "story":
        return "story_node"
    elif state["decision"] == "joke":
        return "joke_node"
    return "poem_node"

builder.add_conditional_edges(
    "router_node",
    route_decision,
    {
        "story_node": "story_node",
        "joke_node": "joke_node",
        "poem_node": "poem_node",
    },
)
```

### Command (Routing from within nodes)

Nodes can return a `Command` to simultaneously update state AND route:

```python
from langgraph.types import Command
from typing import Literal

def classify_intent(state: State) -> Command[Literal["search", "human_review", "draft"]]:
    classification = llm.invoke(...)
    
    if classification["urgency"] == "critical":
        goto = "human_review"
    else:
        goto = "search"
    
    return Command(
        update={"classification": classification},
        goto=goto
    )
```

### Send (Dynamic fan-out / parallelism)

```python
from langgraph.types import Send

def assign_workers(state: State):
    """Create parallel workers dynamically"""
    return [Send("worker_node", {"section": s}) for s in state["sections"]]

builder.add_conditional_edges("orchestrator", assign_workers, ["worker_node"])
```

---

## Workflow Patterns

### 1. Prompt Chaining (Sequential)

```
START → generate → check → improve → polish → END
```

```python
builder.add_edge(START, "generate")
builder.add_conditional_edges("generate", check_quality, {"Fail": "improve", "Pass": END})
builder.add_edge("improve", "polish")
builder.add_edge("polish", END)
```

### 2. Parallelization (Fan-out / Fan-in)

```
START → [node_1, node_2, node_3] → aggregator → END
```

```python
builder.add_edge(START, "node_1")
builder.add_edge(START, "node_2")
builder.add_edge(START, "node_3")
builder.add_edge("node_1", "aggregator")
builder.add_edge("node_2", "aggregator")
builder.add_edge("node_3", "aggregator")
builder.add_edge("aggregator", END)
```

### 3. Routing (Conditional branching)

```python
router = llm.with_structured_output(Route)

def route_decision(state: State):
    if state["decision"] == "story":
        return "llm_call_1"
    elif state["decision"] == "joke":
        return "llm_call_2"
    return "llm_call_3"

builder.add_conditional_edges("router", route_decision, {...})
```

### 4. Evaluator-Optimizer (Feedback loop)

```python
builder.add_edge(START, "generator")
builder.add_edge("generator", "evaluator")
builder.add_conditional_edges(
    "evaluator",
    route_feedback,
    {"Accepted": END, "Rejected + Feedback": "generator"},
)
```

---

## Supervisor / Orchestrator-Worker Pattern

This is the **key pattern for multi-agent systems** like content factories:

```python
from typing import Annotated, List
from typing_extensions import TypedDict
from langgraph.graph import StateGraph, START, END
from langgraph.types import Send
from pydantic import BaseModel, Field
import operator

# 1. Define structured output for planning
class Section(BaseModel):
    name: str = Field(description="Name for this section.")
    description: str = Field(description="Brief overview of topics to cover.")

class Sections(BaseModel):
    sections: List[Section] = Field(description="Sections of the report.")

planner = llm.with_structured_output(Sections)

# 2. Define State
class State(TypedDict):
    topic: str
    sections: list[Section]
    completed_sections: Annotated[list, operator.add]  # Workers write in parallel
    final_report: str

class WorkerState(TypedDict):
    section: Section
    completed_sections: Annotated[list, operator.add]

# 3. Define Nodes
def orchestrator(state: State):
    """Supervisor plans the work"""
    report_sections = planner.invoke([
        SystemMessage(content="Generate a plan for the report."),
        HumanMessage(content=f"Topic: {state['topic']}"),
    ])
    return {"sections": report_sections.sections}

def worker(state: WorkerState):
    """Worker executes a subtask"""
    section = llm.invoke([
        SystemMessage(content="Write a section following the provided name and description."),
        HumanMessage(content=f"Section: {state['section'].name} - {state['section'].description}"),
    ])
    return {"completed_sections": [section.content]}

def synthesizer(state: State):
    """Combine all worker outputs"""
    return {"final_report": "\n\n---\n\n".join(state["completed_sections"])}

# 4. Dynamic fan-out
def assign_workers(state: State):
    return [Send("worker", {"section": s}) for s in state["sections"]]

# 5. Build Graph
builder = StateGraph(State)
builder.add_node("orchestrator", orchestrator)
builder.add_node("worker", worker)
builder.add_node("synthesizer", synthesizer)

builder.add_edge(START, "orchestrator")
builder.add_conditional_edges("orchestrator", assign_workers, ["worker"])
builder.add_edge("worker", "synthesizer")
builder.add_edge("synthesizer", END)

graph = builder.compile()
result = graph.invoke({"topic": "LLM scaling laws"})
```

---

## Agent Pattern (ReAct Loop)

The classic tool-calling agent loop:

```python
from langchain.tools import tool
from langchain.chat_models import init_chat_model
from langgraph.graph import StateGraph, MessagesState, START, END
from langchain.messages import SystemMessage, HumanMessage, ToolMessage
from typing import Literal

model = init_chat_model("claude-sonnet-4-6", temperature=0)

@tool
def multiply(a: int, b: int) -> int:
    """Multiply a and b."""
    return a * b

@tool
def add(a: int, b: int) -> int:
    """Add a and b."""
    return a + b

tools = [add, multiply]
tools_by_name = {tool.name: tool for tool in tools}
model_with_tools = model.bind_tools(tools)

def llm_call(state: MessagesState):
    return {
        "messages": [
            model_with_tools.invoke(
                [SystemMessage(content="You are a helpful assistant.")] + state["messages"]
            )
        ]
    }

def tool_node(state: dict):
    result = []
    for tool_call in state["messages"][-1].tool_calls:
        tool = tools_by_name[tool_call["name"]]
        observation = tool.invoke(tool_call["args"])
        result.append(ToolMessage(content=observation, tool_call_id=tool_call["id"]))
    return {"messages": result}

def should_continue(state: MessagesState) -> Literal["tool_node", "__end__"]:
    if state["messages"][-1].tool_calls:
        return "tool_node"
    return END

builder = StateGraph(MessagesState)
builder.add_node("llm_call", llm_call)
builder.add_node("tool_node", tool_node)
builder.add_edge(START, "llm_call")
builder.add_conditional_edges("llm_call", should_continue, ["tool_node", END])
builder.add_edge("tool_node", "llm_call")

agent = builder.compile()
result = agent.invoke({"messages": [HumanMessage(content="Add 3 and 4.")]})
```

---

## Persistence & Checkpointing

Enable state persistence across runs and failures:

```python
from langgraph.checkpoint.memory import MemorySaver

memory = MemorySaver()
graph = builder.compile(checkpointer=memory)

# Each thread has its own persistent state
config = {"configurable": {"thread_id": "user_123"}}
result = graph.invoke({"messages": [HumanMessage(content="Hi")]}, config)

# Resume the same thread later
result2 = graph.invoke({"messages": [HumanMessage(content="What did I say?")]}, config)
```

For production, use PostgreSQL:
```python
from langgraph.checkpoint.postgres import PostgresSaver

checkpointer = PostgresSaver.from_conn_string("postgresql://...")
graph = builder.compile(checkpointer=checkpointer)
```

---

## Streaming

Stream real-time outputs from graph execution:

```python
# Stream updates per node
for chunk in graph.stream({"messages": [HumanMessage(content="Hi")]}, stream_mode="updates"):
    print(chunk)

# Stream values (full state after each step)
for chunk in graph.stream({"messages": [HumanMessage(content="Hi")]}, stream_mode="values"):
    print(chunk)
```

---

## Interrupts (Human-in-the-Loop)

### Dynamic Interrupts (Recommended)

```python
from langgraph.types import interrupt, Command

def human_review(state: State) -> Command[Literal["send_reply", "__end__"]]:
    """Pause for human review"""
    human_decision = interrupt({
        "draft_response": state["draft_response"],
        "action": "Please review and approve/edit this response"
    })
    
    if human_decision.get("approved"):
        return Command(
            update={"draft_response": human_decision.get("edited_response", state["draft_response"])},
            goto="send_reply"
        )
    else:
        return Command(update={}, goto=END)
```

### Resuming after interrupt:

```python
from langgraph.types import Command

config = {"configurable": {"thread_id": "review_123"}}

# First run — hits interrupt
result = graph.invoke(initial_state, config)
print(result['__interrupt__'])

# Resume with human input
human_response = Command(resume={"approved": True, "edited_response": "..."})
final_result = graph.invoke(human_response, config)
```

---

## Memory

### Short-term (Thread-scoped)

Managed automatically via checkpointer — each `thread_id` maintains its own conversation history.

### Long-term (Cross-thread)

Use the Store API:
```python
from langgraph.store.memory import InMemoryStore

store = InMemoryStore()
graph = builder.compile(checkpointer=memory, store=store)

# Store and retrieve across threads
store.put(("users", "user_123"), "preferences", {"theme": "dark"})
item = store.get(("users", "user_123"), "preferences")
```

---

## Subgraphs

Compose complex systems from smaller graphs:

```python
# Define inner graph
inner_builder = StateGraph(InnerState)
inner_builder.add_node("inner_node", inner_function)
inner_builder.add_edge(START, "inner_node")
inner_builder.add_edge("inner_node", END)
inner_graph = inner_builder.compile()

# Use as a node in outer graph
outer_builder = StateGraph(OuterState)
outer_builder.add_node("inner_graph", inner_graph)
outer_builder.add_edge(START, "inner_graph")
outer_builder.add_edge("inner_graph", END)
outer_graph = outer_builder.compile()
```

---

## Fault Tolerance & Error Handling

> **Source:** Curated from official LangGraph docs + [machinelearningplus.com guide](https://machinelearningplus.com/gen-ai/langgraph-error-handling-retries-fallback-strategies/)

Production agents fail. APIs time out, LLMs return garbled JSON, tools throw unexpected errors.
The question isn't *will* they fail — it's *will they bounce back*. Here are **7 battle-tested strategies**.

### Strategy 1: Safe Nodes (try/except)

Wrap risky calls in try/except and return a valid state update instead of crashing:

```python
def safe_fetch_node(state: MessagesState):
    """Fetch node with structured error handling."""
    query = state["messages"][-1].content
    try:
        result = call_external_api(query)
        return {"messages": [AIMessage(content=result)]}
    except (TimeoutError, ConnectionError) as e:
        error_type = type(e).__name__
        return {"messages": [AIMessage(
            content=f"[{error_type}] {str(e)}. Continuing with available info."
        )]}
```

> **Rule:** Always specify which exceptions you expect. Never use bare `except:`.

### Strategy 2: Manual Retry with State

Store retry count in state and use conditional edges for the loop:

```python
class RetryState(TypedDict):
    messages: Annotated[list, lambda a, b: a + b]
    retry_count: int
    max_retries: int
    last_error: str

def unreliable_node(state: RetryState):
    try:
        if random.random() < 0.6:
            raise ConnectionError("Service temporarily unavailable")
        return {"messages": [AIMessage(content="Success!")], "retry_count": 0, "last_error": ""}
    except ConnectionError as e:
        return {"messages": [], "retry_count": state.get("retry_count", 0) + 1, "last_error": str(e)}

def should_retry(state: RetryState) -> str:
    if state.get("retry_count", 0) >= state.get("max_retries", 3):
        return "give_up"
    if state.get("last_error"):
        return "retry"
    return "continue"

def give_up_node(state: RetryState):
    return {"messages": [AIMessage(
        content=f"Failed after {state['retry_count']} attempts. Last error: {state['last_error']}"
    )]}

builder = StateGraph(RetryState)
builder.add_node("attempt", unreliable_node)
builder.add_node("give_up", give_up_node)
builder.add_edge(START, "attempt")
builder.add_conditional_edges("attempt", should_retry, {
    "retry": "attempt",
    "give_up": "give_up",
    "continue": END,
})
builder.add_edge("give_up", END)
```

### Strategy 3: RetryPolicy (Built-in, Recommended)

LangGraph's built-in retry with exponential backoff — one line per node:

```python
from langgraph.types import RetryPolicy

# Basic: 5 attempts with exponential backoff (1s, 2s, 4s, 8s...)
builder.add_node(
    "api_call",
    flaky_api_node,
    retry=RetryPolicy(max_attempts=5, initial_interval=1.0)
)
```

**RetryPolicy Parameters:**

| Parameter | Default | Description |
|-----------|---------|-------------|
| `initial_interval` | `0.5` | Seconds before first retry |
| `backoff_factor` | `2.0` | Multiplier for each subsequent wait |
| `max_attempts` | `3` | Maximum total attempts |
| `max_interval` | `128.0` | Cap on wait time between retries |
| `jitter` | `True` | Add randomness to prevent thundering herd |
| `retry_on` | (most errors) | Function or exception type to filter retryable errors |

**Selective retry (only retry transient errors):**

```python
def should_retry_error(error: Exception) -> bool:
    """Only retry transient network errors, not logic bugs."""
    return isinstance(error, (ConnectionError, TimeoutError))

builder.add_node(
    "selective_retry",
    flaky_api_node,
    retry=RetryPolicy(max_attempts=3, retry_on=should_retry_error)
)
```

### Strategy 4: Error Handlers (langgraph >= 1.2)

Node-level error handlers that compensate and reroute on failure:

```python
from langgraph.errors import NodeError
from langgraph.types import Command, RetryPolicy

def payment_error_handler(state: State, error: NodeError) -> Command:
    """Compensate failed payment and reroute to finalize."""
    return Command(
        update={"status": f"compensated: {error.error}"},
        goto="finalize",
    )

builder.add_node(
    "charge_payment",
    charge_payment,
    retry_policy=RetryPolicy(max_attempts=3, retry_on=ConnectionError),
    error_handler=payment_error_handler,
)
```

### Strategy 5: LLM Fallback Chains

Use `.with_fallbacks()` to chain LLM providers — auto-switches on failure:

```python
from langchain_openai import ChatOpenAI

def create_resilient_llm():
    """GPT-4o primary → GPT-4o-mini fallback (cheaper + still works)."""
    primary = ChatOpenAI(model="gpt-4o", timeout=30, max_retries=3)
    fallback = ChatOpenAI(model="gpt-4o-mini", timeout=30, max_retries=3)
    return primary.with_fallbacks([fallback])

resilient_llm = create_resilient_llm()
```

**Node-level fallback pattern (for any node, not just LLMs):**

```python
class FallbackState(TypedDict):
    messages: Annotated[list, lambda a, b: a + b]
    primary_failed: bool

def primary_node(state: FallbackState):
    try:
        response = llm.invoke(state["messages"])
        return {"messages": [response], "primary_failed": False}
    except Exception as e:
        return {"messages": [AIMessage(content=f"Primary failed: {e}")], "primary_failed": True}

def fallback_node(state: FallbackState):
    query = state["messages"][0].content
    return {"messages": [AIMessage(content=f"Basic response to: '{query}'")]}

def route_after_primary(state: FallbackState) -> str:
    return "fallback" if state.get("primary_failed") else "done"

builder = StateGraph(FallbackState)
builder.add_node("primary", primary_node)
builder.add_node("fallback", fallback_node)
builder.add_edge(START, "primary")
builder.add_conditional_edges("primary", route_after_primary, {"fallback": "fallback", "done": END})
builder.add_edge("fallback", END)
```

### Strategy 6: ToolNode Error Handling

LangGraph's `ToolNode` has built-in error handling via `handle_tool_errors`:

```python
from langgraph.prebuilt import ToolNode

# Option 1: Catch all → return error text to LLM (self-correction)
tool_node = ToolNode(tools, handle_tool_errors=True)

# Option 2: Custom error message
tool_node = ToolNode(tools, handle_tool_errors="Tool failed. Try different parameters.")

# Option 3: Custom handler function
def handle_tool_error(error: Exception) -> str:
    if isinstance(error, ValueError):
        return f"Invalid input: {error}. Check your parameters."
    return f"Tool error: {error}. Try a different approach."

tool_node = ToolNode(tools, handle_tool_errors=handle_tool_error)

# Option 4: Catch only specific exception types
tool_node = ToolNode(tools, handle_tool_errors=(ValueError,))
```

> **Anti-pattern:** Don't swallow errors inside `@tool` functions. Let `ToolNode` handle them so the LLM sees the error and can self-correct.

```python
# ❌ BAD — LLM can't distinguish error from valid response
@tool
def my_tool(query: str) -> str:
    try:
        return do_work(query)
    except Exception:
        return "Something went wrong"

# ✅ GOOD — Let ToolNode catch and format the error
@tool
def my_tool(query: str) -> str:
    return do_work(query)  # Errors handled by ToolNode
```

### Strategy 7: Graceful Degradation (3 Tiers)

When everything is failing, degrade gracefully instead of crashing:

| Tier | Behavior | User Impact |
|------|----------|-------------|
| **1** | Retry and succeed | Zero — user never knows |
| **2** | Switch to backup | Thinner response, still useful |
| **3** | Be honest and guide | Tell user what failed + suggest next steps |

```python
class DegradationState(TypedDict):
    messages: Annotated[list, lambda a, b: a + b]
    degradation_level: int  # 0=full, 1=partial, 2=minimal

def smart_response_node(state: DegradationState):
    level = state.get("degradation_level", 0)
    if level == 0:
        return {"messages": [AIMessage(content="Full response with all data sources.")]}
    elif level == 1:
        return {"messages": [AIMessage(content="Partial response. Some sources unavailable.")]}
    else:
        return {"messages": [AIMessage(
            content="I'm having trouble accessing my tools. "
                    "Here's what I know from training data. "
                    "Please verify independently."
        )]}
```

> **Golden Rule:** Degradation must be honest. Never pretend all is well when it's not.

### Strategy Bonus: Error Tracking in State

Log errors into state for downstream nodes and production monitoring:

```python
from datetime import datetime

class ErrorTrackingState(TypedDict):
    messages: Annotated[list, lambda a, b: a + b]
    errors: Annotated[list[dict], lambda a, b: a + b]

def node_with_error_tracking(node_name: str, operation):
    """Reusable wrapper that adds error tracking to any node."""
    def wrapped(state: ErrorTrackingState):
        try:
            return operation(state)
        except Exception as e:
            error_info = {
                "node": node_name,
                "error_type": type(e).__name__,
                "message": str(e),
                "timestamp": datetime.now().isoformat(),
            }
            return {"messages": [], "errors": [error_info]}
    return wrapped

# Usage
builder.add_node("step1", node_with_error_tracking("step1", step_one_fn))
builder.add_node("step2", node_with_error_tracking("step2", step_two_fn))
```

### Production Shield Stack (Recommended)

Combine all strategies into a **3-layer defense**:

```python
# Layer 1: ToolNode catches tool errors → LLM self-corrects
tool_node = ToolNode(tools, handle_tool_errors=True)

# Layer 2: RetryPolicy on tools node → handles transient failures
builder.add_node("tools", tool_node, retry=RetryPolicy(max_attempts=3, initial_interval=1.0))

# Layer 3: Agent node try/except → catches LLM failures gracefully
def agent_node(state: MessagesState):
    try:
        response = resilient_llm.invoke(state["messages"])  # Uses .with_fallbacks()
        return {"messages": [response]}
    except Exception as e:
        return {"messages": [AIMessage(
            content="I'm having trouble. Could you rephrase your question?"
        )]}
```

### LLM-Recoverable Errors (via Command)

```python
from langgraph.types import Command

def execute_tool(state: State) -> Command[Literal["agent", "execute_tool"]]:
    try:
        result = run_tool(state['tool_call'])
        return Command(update={"tool_result": result}, goto="agent")
    except ToolError as e:
        return Command(
            update={"tool_result": f"Tool error: {str(e)}"},
            goto="agent"  # Send error back to LLM for self-correction
        )
```

---

## Observability

### LangSmith Integration

```bash
export LANGSMITH_TRACING=true
export LANGSMITH_API_KEY=your-key
export LANGSMITH_PROJECT=your-project
```

### Langfuse Integration

```python
from langfuse.callback import CallbackHandler

langfuse_handler = CallbackHandler(
    public_key="pk-...",
    secret_key="sk-...",
    host="https://cloud.langfuse.com"
)

# Pass as config to graph invocation
result = graph.invoke(
    {"messages": [HumanMessage(content="Hi")]},
    config={"callbacks": [langfuse_handler]}
)
```

---

## Docker & Production

### Application Structure

```
my_agent/
├── pyproject.toml
├── Dockerfile
├── langgraph.json          # LangGraph config
├── .env                    # Environment variables
└── src/
    └── my_agent/
        ├── __init__.py
        ├── graph.py        # Graph definition
        ├── state.py        # State schemas
        ├── nodes/          # Node functions
        │   ├── __init__.py
        │   ├── supervisor.py
        │   ├── worker.py
        │   └── tools.py
        └── config/         # Channel configs
            └── channels.json
```

### Dockerfile

```dockerfile
FROM python:3.12-slim

WORKDIR /app
COPY pyproject.toml .
RUN pip install -e .

COPY src/ src/
COPY langgraph.json .

CMD ["python", "-m", "langgraph", "up"]
```

### langgraph.json

```json
{
  "dependencies": ["."],
  "graphs": {
    "agent": "./src/my_agent/graph.py:graph"
  },
  "env": ".env"
}
```

---

## Quick Reference Cheatsheet

### Imports

```python
# Core
from langgraph.graph import StateGraph, MessagesState, START, END
from langgraph.types import Command, Send, interrupt, RetryPolicy
from langgraph.func import entrypoint, task
from langgraph.checkpoint.memory import MemorySaver

# LangChain
from langchain.chat_models import init_chat_model
from langchain.tools import tool
from langchain.messages import (
    SystemMessage, HumanMessage, AIMessage, ToolMessage, AnyMessage
)
from langchain_core.messages import BaseMessage
from pydantic import BaseModel, Field

# Typing
from typing import Annotated, Literal, List
from typing_extensions import TypedDict
import operator
```

### State Patterns

```python
# Simple
class State(TypedDict):
    value: str

# With reducers
class State(TypedDict):
    messages: Annotated[list, operator.add]

# With messages
from langgraph.graph import MessagesState  # Pre-built
```

### Edge Patterns

```python
builder.add_edge(START, "a")                           # Fixed
builder.add_edge("a", END)                             # Fixed
builder.add_conditional_edges("a", router_fn, {...})   # Dynamic
```

### Invocation Patterns

```python
result = graph.invoke(input)                           # Sync
result = await graph.ainvoke(input)                    # Async
for chunk in graph.stream(input, stream_mode="updates"): ...  # Stream
```

### Config Pattern

```python
config = {"configurable": {"thread_id": "unique_id"}}
result = graph.invoke(input, config)
```

---

## Links to Official Documentation

- [LangGraph Overview](https://docs.langchain.com/oss/python/langgraph/overview)
- [Graph API](https://docs.langchain.com/oss/python/langgraph/graph-api)
- [Functional API](https://docs.langchain.com/oss/python/langgraph/functional-api)
- [Workflows + Agents](https://docs.langchain.com/oss/python/langgraph/workflows-agents)
- [Thinking in LangGraph](https://docs.langchain.com/oss/python/langgraph/thinking-in-langgraph)
- [Persistence](https://docs.langchain.com/oss/python/langgraph/persistence)
- [Streaming](https://docs.langchain.com/oss/python/langgraph/streaming)
- [Interrupts](https://docs.langchain.com/oss/python/langgraph/interrupts)
- [Memory](https://docs.langchain.com/oss/python/langgraph/add-memory)
- [Subgraphs](https://docs.langchain.com/oss/python/langgraph/use-subgraphs)
- [API Reference](https://reference.langchain.com/python/langgraph/)
- [LangGraph GitHub](https://github.com/langchain-ai/langgraph)
