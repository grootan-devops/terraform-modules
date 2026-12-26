import { util } from '@aws-appsync/utils';

export function onPublish(ctx) {
  return ctx.events;
}

export function onSubscribe(ctx) {
  if (ctx.info.channel.path !== `/orders/${ctx.identity.sub}`) {
    util.unauthorized();
  }
}
