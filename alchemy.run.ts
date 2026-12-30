import * as Alchemy from "alchemy";
import * as Command from "alchemy/Command";
import * as Config from "effect/Config";
import * as Effect from "effect/Effect";
import * as Schema from "effect/Schema";

const octet = "(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])";
const sshTarget = Schema.String.check(
  Schema.isPattern(
    new RegExp(
      `^(?!devbox@)[a-z_][a-z0-9_-]{0,31}@(?:${octet}\\.){3}${octet}$`,
      "u"
    ),
    {
      message:
        "Set DEVBOX_SSH to the SSH administrator and IPv4 address, e.g. ubuntu@192.0.2.10",
    }
  )
);

export default Alchemy.Stack(
  "Devbox",
  { providers: Command.providers(), state: Alchemy.localState() },
  Effect.gen(function* prepareServer() {
    const target = yield* Config.schema(sshTarget, "DEVBOX_SSH");
    yield* Command.Exec("Bootstrap", {
      command: "bash devbox.sh bootstrap",
      env: { DEVBOX_SSH: target },
      memo: false,
      timeout: "15 minutes",
    });
    return { target };
  })
);
