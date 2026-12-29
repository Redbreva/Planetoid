// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
export default {
  // How far the ship must have moved, in the game's units.
  stepRight: 60, mouseRight: 60, stickRight: 60,
  // How long the ship has to brake, turn and get there when the mouse crosses to its other side.
  mouseTurn: 2500,
  // The engine is felt while it thrusts.
  hums: { on: 'pad.axes[0] = 1', off: 'pad.axes[0] = 0' },
  // Most of the sky is empty, so there is something to hit.
  beforeFiring: 'webGame.game.test_set(1, 0)',
  // Before the ship is left to its fate: hives to shoot until the score beats the lowest in the table, then collisions.
  goodScore: `(() => { const g = webGame.game;
    for (let i = 0; i < 36000 && g.test_state(4) !== 2; i++) {
      if (g.test_state(4) === 0) { g.game_key(122, 1, 0); webGame.step(1 / 60); g.game_key(122, 0, 0); }
      if (i % 30 === 0) { g.game_key(49, 0, 0); g.game_key(49, 1, 32); }
      if (i % 60 === 0 && g.test_state(4) === 1) g.test_set(g.test_state(0) < 6000 ? 1 : 2, 0);
      webGame.step(1 / 60);
    }
    g.game_key(49, 0, 0); })()`,
  // Every frame of the forty minutes: hives, a new wave every 50 seconds, and now and then the planet lost.
  keepGoing: `if (g.test_state(4) === 1) {
    if (i % 1500 === 700) g.test_set(1, 0);
    if (i % 3000 === 0) g.test_set(0, 0);
    if (i % 12000 === 11000) g.test_set(3, 0);
    soak.lost = Math.max(soak.lost ?? 0, g.test_state(8));
  }`,
};
