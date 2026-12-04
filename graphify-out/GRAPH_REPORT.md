# Graph Report - promptinvoice_be  (2026-11-27)

## Corpus Check
- 167 files · ~22,671 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 33 file(s) not represented in the graph (top: (none) 22, .erb 10, .ru 1)

## Summary
- 85 nodes · 38 edges · 59 communities (1 shown, 58 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Message
- ConversationTest
- Messaging::ProcessInboundEvent
- Webhooks::Meta::WhatsappTest

## God Nodes (most connected - your core abstractions)
1. `Messaging::ProcessInboundEvent` - 10 edges
2. `Message` - 7 edges
3. `Webhooks::Meta::WhatsappTest` - 4 edges
4. `Webhooks` - 2 edges
5. `Webhooks::Meta` - 2 edges
6. `ConversationTest` - 2 edges
7. `Messaging` - 2 edges
8. `OpenApi::EnvelopeTest` - 2 edges

## Surprising Connections (you probably didn't know these)
- None detected - all connections are within the same source files.

## Import Cycles
- None detected.

## Communities (59 total, 58 thin omitted)

### Community 41 - "Webhooks::Meta::WhatsappTest"
Cohesion: 0.22
Nodes (4): OpenApi::EnvelopeTest, Webhooks, Webhooks::Meta, Webhooks::Meta::WhatsappTest

## Knowledge Gaps
- **58 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Message` connect `Message` to `Messaging::ProcessInboundEvent`?**
  _High betweenness centrality (0.020) - this node is a cross-community bridge._
- **Why does `Messaging::ProcessInboundEvent` connect `Messaging::ProcessInboundEvent` to `Message`?**
  _High betweenness centrality (0.019) - this node is a cross-community bridge._