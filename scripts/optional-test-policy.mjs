// Loaded only by the bundle's unsigned Windows packaging commands.
// Both preflight and electron-builder import the same upstream policy resolver.
import { registerHooks } from 'node:module'

registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier !== './desktop-policy-environment.mjs' ||
        !/\/apps\/desktop\/scripts\/(desktop-package-environment|electron-builder-config)\.mjs$/.test(context.parentURL ?? '')) {
      return nextResolve(specifier, context)
    }
    const original = nextResolve(specifier, context).url
    const wrapper = `
      import { resolveDesktopPolicyEnvironment as resolvePolicy } from ${JSON.stringify(original)}
      export function resolveDesktopPolicyEnvironment(env) {
        const deployment = env.DSH_DESKTOP_AUTO_UPDATE_ENV?.trim() || 'test'
        if (deployment === 'test' && !env.DSH_DESKTOP_MANDATORY_UPDATE_TEST_ORIGIN?.trim()
            && env.DSH_DESKTOP_UNSIGNED !== '0') return undefined
        return resolvePolicy(env)
      }
    `
    return { shortCircuit: true, url: 'data:text/javascript,' + encodeURIComponent(wrapper) }
  },
})
