---
name: mermaid-quote-labels
description: mermaid 다이어그램을 쓰거나 고칠 때 쓴다(PR 본문, 문서, 이슈). 노드·subgraph·edge 글자를 따옴표로 감싸 렌더링 오류를 막는다.
---

mermaid 블록의 모든 글자를 따옴표로 감싼다. 내용에 특수문자가 없어도 감싼다.

| 대상 | 형식 |
|---|---|
| 노드 | `A["운영자 · 콘솔(관리용)"]`, `B("...")`, `C{"..."}` |
| subgraph | `subgraph S1["..."]` |
| edge | `A -- "..." --> B`, `A -->|"..."| B` |

글자 안에 `"`가 필요하면 `#quot;`로 쓴다.

**완료 기준**: 올리기 전에 블록의 노드·subgraph·edge 글자가 모두 따옴표 안에 있다.
