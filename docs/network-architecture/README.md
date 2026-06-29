# MavioNetwork Request Architecture - B

B edition splits the request architecture into smaller editable Mermaid diagrams.
Use this when the all-in-one SVG is too dense for code review or onboarding.

## Diagrams

| File | Focus |
| --- | --- |
| [00-request-lifecycle.mmd](00-request-lifecycle.mmd) / [SVG](00-request-lifecycle.svg) | One logical request from caller to decoded response, including replay loops. |
| [01-endpoint-definition.mmd](01-endpoint-definition.mmd) / [SVG](01-endpoint-definition.svg) | Endpoint model, destination safety, request task, response decoder, and endpoint factories. |
| [02-app-wiring.mmd](02-app-wiring.mmd) / [SVG](02-app-wiring.svg) | App-side dependency wiring into `NetworkClient` and coordinated auth refresh. |
| [03-pipeline-auth-retry.mmd](03-pipeline-auth-retry.mmd) / [SVG](03-pipeline-auth-retry.svg) | `EndpointPipeline`, proactive refresh, 401 replay, single-flight refresh, and transport retry. |
| [04-request-transport.mmd](04-request-transport.mmd) / [SVG](04-request-transport.svg) | URL/header/body preparation, `URLSession` transport, delegate routing, body limits, and upload progress. |
| [05-response-error-logging.mmd](05-response-error-logging.mmd) / [SVG](05-response-error-logging.svg) | Status classification, decoding, `NetworkError`, retained diagnostics, cancellation, and structured logging. |

## Render

```sh
npx -y @mermaid-js/mermaid-cli -i docs/network-architecture/00-request-lifecycle.mmd -o docs/network-architecture/00-request-lifecycle.svg -b white
```

To render all split diagrams:

```sh
for file in docs/network-architecture/*.mmd; do
  npx -y @mermaid-js/mermaid-cli -i "$file" -o "${file%.mmd}.svg" -b white
done
```

## Preview

![Request lifecycle](00-request-lifecycle.svg)

![Endpoint definition](01-endpoint-definition.svg)

![App wiring](02-app-wiring.svg)

![Pipeline auth retry](03-pipeline-auth-retry.svg)

![Request transport](04-request-transport.svg)

![Response error logging](05-response-error-logging.svg)
