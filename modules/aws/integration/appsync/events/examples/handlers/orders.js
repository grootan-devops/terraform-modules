export const onPublish = {
  request(ctx) {
    return {
      operation: 'PutEvents',
      events: ctx.events.map((event) => ({ source: 'shop.live', detailType: 'OrderChanged', detail: event.payload })),
    };
  },
  response(ctx) {
    return ctx.events;
  },
};
