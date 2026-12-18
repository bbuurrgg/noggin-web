import { BackendError, getBackend, CraneTaskBackend } from '../backend/index.js';

type ToolResult = {
  content: { type: 'text'; text: string }[];
  isError?: boolean;
};

/** Runs a tool body against the configured backend and formats the result. */
export async function runTool(body: (backend: CraneTaskBackend) => Promise<unknown>): Promise<ToolResult> {
  try {
    const result = await body(await getBackend());
    const text = typeof result === 'string' ? result : JSON.stringify(result, null, 2);
    return { content: [{ type: 'text', text }] };
  } catch (err) {
    const message =
      err instanceof BackendError || (err instanceof Error && err.name === 'UploadValidationError')
        ? err.message
        : 'Unexpected error. See the MCP server log for details.';
    if (!(err instanceof BackendError)) console.error('[CraneTask MCP] Tool failed:', err);
    return { isError: true, content: [{ type: 'text', text: message }] };
  }
}
