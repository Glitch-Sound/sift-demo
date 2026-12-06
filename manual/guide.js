'use strict';

// Direct links to the guide do not pretend they can return to an existing game.
if (new URLSearchParams(window.location.search).get('from') === 'game') {
  const close = document.getElementById('close-guide');
  const returnGuide = document.getElementById('return-guide');
  returnGuide.hidden = false;
  close.hidden = false;
  close.addEventListener('click', () => window.close());
}
