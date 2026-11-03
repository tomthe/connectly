// Fake members, posts and ads. Photos live in img/ (prompts in IMAGE_PROMPTS.md);
// missing photos are replaced by initials / emoji placeholders.
const PEOPLE = {
  gertrude: {
    name: 'Gertrude Hoffmann', age: 71, place: 'Bremen, Germany', photo: 'img/people/gertrude.jpg',
    cover: 'img/covers/gertrude.jpg', coverEmoji: '🧶📚',
    job: 'Retired school librarian', joined: 'March 2023 (set up by grandson Lukas)',
    bio: 'Grandmother of six. Knitting a scarf for each of them, currently on scarf number two. ' +
         'Still finding out where the internet keeps its letters.',
    interests: ['Knitting & crochet', 'Crosswords & sudoku', 'Grandchildren (showing photos of)'],
    facts: ['Favourite font size: 24 pt', 'Has read every book in the Bremen city library. Twice.'],
  },
  walter: {
    name: 'Walter Okafor', age: 67, place: 'Manchester, United Kingdom', photo: 'img/people/walter.jpg',
    cover: 'img/covers/walter.jpg', coverEmoji: '🚌⏰',
    job: 'Retired bus driver (38 years, never late)', joined: 'January 2022',
    bio: 'If you are on time, you are late. If you are early, you are on time. ' +
         'If you are four hours early, you are Walter.',
    interests: ['Classic rock', 'Cars & motoring', 'The weather (discussing it)'],
    facts: ['Owns 3 watches, wears 2 at once', 'Once arrived at a wedding before the bride. And the groom. And the church.'],
  },
  brenda: {
    name: 'Brenda Kowalski', age: 63, place: 'Milwaukee, USA', photo: 'img/people/brenda.jpg',
    cover: 'img/covers/brenda.jpg', coverEmoji: '🍅🌻',
    job: 'Retired nurse, full-time gardener', joined: 'June 2021',
    bio: 'Growing tomatoes since 1979. Undefeated neighbourhood champion 2019-2025. ' +
         'Harold, I know you are reading this.',
    interests: ['Gardening', 'Early-bird dinner specials', 'Retirement planning'],
    facts: ['Talks to her tomatoes', 'The tomatoes listen. Harold\'s don\'t.'],
  },
  harold: {
    name: 'Harold Jensen', age: 70, place: 'Milwaukee, USA', photo: 'img/people/harold.jpg',
    cover: 'img/covers/harold.jpg', coverEmoji: '🍅⛳',
    job: 'Retired accountant', joined: 'June 2021 (one day after Brenda)',
    bio: 'Golf, gardening, and measuring things very precisely. Lives next door to Brenda. ' +
         'Has bought a new kitchen scale. Twice.',
    interests: ['Golf', 'Gardening', 'Cars & motoring'],
    facts: ['Owns 4 kitchen scales', 'Has a spreadsheet for tomato weights since 2004'],
  },
  peggy: {
    name: 'Margaret "Peggy" O\'Brien', age: 74, place: 'Cork, Ireland', photo: 'img/people/peggy.jpg',
    cover: 'img/covers/peggy.jpg', coverEmoji: '💌⛪',
    job: 'Retired post office clerk', joined: 'October 2020',
    bio: 'I share what is important. If you do not forward it to ten friends, that is on you.',
    interests: ['Ballroom dancing', 'Birdwatching', 'Grandchildren (showing photos of)'],
    facts: ['Has forwarded 2,431 chain messages', 'Has never been cursed, so it is working'],
  },
  kenji: {
    name: 'Kenji Watanabe', age: 66, place: 'Osaka, Japan', photo: 'img/people/kenji.jpg',
    cover: 'img/covers/kenji.jpg', coverEmoji: '🔧💻',
    job: 'Retired electrical engineer, unpaid IT support for the whole building', joined: 'April 2019',
    bio: 'Yes, I can fix your printer. No, I cannot fix it over the phone. ' +
         'Yes, I will come over anyway.',
    interests: ['Technology (mostly asking for help)', 'Birdwatching', 'Crosswords & sudoku'],
    facts: ['Has explained "the cloud" 112 times', 'Building residents bring him cake. It works.'],
  },
  rosa: {
    name: 'Rosa Martínez', age: 58, place: 'Valencia, Spain', photo: 'img/people/rosa.jpg',
    cover: 'img/covers/rosa.jpg', coverEmoji: '🏓💃',
    job: 'Dance teacher, pickleball enthusiast', joined: 'August 2023',
    bio: 'Life begins at 50, pickleball at 55, and my knee complaints at 56.',
    interests: ['Pickleball', 'Ballroom dancing', 'Cruises'],
    facts: ['Second place, Valencia senior pickleball 2025 (of two)', 'Teaches salsa on Tuesdays'],
  },
  dieter: {
    name: 'Dieter Brandt', age: 72, place: 'Rostock, Germany', photo: 'img/people/dieter.jpg',
    cover: 'img/covers/dieter.jpg', coverEmoji: '⛵🌧️',
    job: 'Retired sea captain', joined: 'February 2024',
    bio: 'Fifty years at sea, no problem. Five minutes with a video call, big problem.',
    interests: ['The weather (discussing it)', 'Demography', 'Birdwatching'],
    facts: ['Knows the wind speed at all times', 'Reads population statistics for fun (ask him about Rostock)'],
  },
  joyce: {
    name: 'Joyce Adeyemi', age: 61, place: 'Toronto, Canada', photo: 'img/people/joyce.jpg',
    cover: 'img/covers/joyce.jpg', coverEmoji: '🚢🍽️',
    job: 'Retired bank manager, cruise reviewer', joined: 'May 2022',
    bio: 'Dinner at 4:45. Bed at 8:30. Cruise ship by spring. Living my best life.',
    interests: ['Cruises', 'Early-bird dinner specials', 'Retirement planning'],
    facts: ['37 cruises and counting', 'Has rated every cruise buffet on a 10-point scale'],
  },
};

const POSTS = [
  {
    id: 1, by: 'gertrude', time: '12 min', likes: 48,
    text: 'HOW DO I MAKE THE LETTERS SMALL AGAIN. MY GRANDSON SAYS I AM SHOUTING. I AM NOT SHOUTING. I AM WRITING.',
    comments: [
      { by: 'kenji', text: 'Dear Gertrude, there is a key on the left called "Caps Lock". Press it once. I can come over if you are in Osaka.' },
      { by: 'gertrude', text: 'thank you kenji. it worked. why does nobody tell you these things' },
    ],
  },
  {
    id: 2, by: 'walter', time: '1 h', likes: 112, img: 'img/posts/airport.jpg', emoji: '✈️🕰️',
    caption: 'Walter at an empty airport',
    text: 'Arrived at the airport in good time. Flight leaves tomorrow morning. Security says I am now their favourite passenger.',
    comments: [
      { by: 'joyce', text: 'Walter, this is the third time this year 😂' },
      { by: 'walter', text: 'And I have not missed a single flight, Joyce.' },
    ],
  },
  {
    id: 3, by: 'brenda', time: '2 h', likes: 87, img: 'img/posts/tomato.jpg', emoji: '🍅⚖️',
    caption: 'A very large tomato on a kitchen scale',
    text: 'First tomato of the season! 412 grams. 🍅\nNot that I am counting. But Harold\'s was 398.',
    comments: [
      { by: 'harold', text: 'My scale says your tomato is 401 grams. I have checked it against my other three scales.' },
      { by: 'brenda', text: 'Harold, you were not in my kitchen.' },
      { by: 'harold', text: 'I have binoculars, Brenda.' },
    ],
  },
  {
    id: 4, by: 'peggy', time: '3 h', likes: 9,
    text: '⚠️⚠️ IMPORTANT ⚠️⚠️ Connectly will start charging money on Tuesday unless you copy this message and post it on your page!!! ' +
          'My niece\'s friend works in computers and she says it is TRUE. Share before midnight!!!',
    comments: [
      { by: 'kenji', text: 'Peggy, this is not true. This is the fourth time this month.' },
      { by: 'peggy', text: 'Better safe than sorry Kenji. I have shared it to all my groups.' },
      { by: 'dieter', text: 'Shared. Just in case.' },
    ],
  },
  {
    id: 5, by: 'dieter', time: '4 h', likes: 203, img: 'img/posts/videocall.jpg', emoji: '👓📹',
    caption: 'A man on a video call looking for his glasses, which are on his forehead',
    text: 'Tried to call my sister. Called the whole sailing club instead. 47 people watched me look for my glasses for 10 minutes.\n' +
          'They were on my head. 47 people knew. Nobody said anything.',
    comments: [
      { by: 'gertrude', text: 'Dieter this happens to me every day. Usually without the camera.' },
      { by: 'rosa', text: 'Best meeting the sailing club ever had 😂' },
    ],
  },
  {
    id: 6, by: 'joyce', time: '5 h', likes: 64, img: 'img/posts/dinner.jpg', emoji: '🍽️🌅',
    caption: 'An almost empty restaurant at 4:45 pm',
    text: 'Dinner at 4:45. Got the best table, the biggest portion and the waiter\'s full attention. In bed by 8:30.\n' +
          'Young people call this "boring". I call it "winning".',
    comments: [
      { by: 'brenda', text: 'The early-bird special is the greatest invention of the 20th century. After the dishwasher.' },
    ],
  },
  {
    id: 7, by: 'rosa', time: 'Yesterday', likes: 156, img: 'img/posts/pickleball.jpg', emoji: '🏓🥈',
    caption: 'Rosa with a silver medal and a knee bandage',
    text: 'SECOND PLACE at the Valencia senior pickleball tournament!! 🥈\nThere were two of us. My knee came first - in complaining.',
    comments: [
      { by: 'walter', text: 'A medal is a medal! Congratulations Rosa.' },
      { by: 'rosa', text: 'Thank you Walter! The other lady is 81. Next year she is mine.' },
    ],
  },
  {
    id: 8, by: 'kenji', time: 'Yesterday', likes: 71,
    text: 'Today I explained "the cloud" to my neighbours. Mrs. Tanaka now checks the sky before she saves her photos.\n' +
          'I did not correct her. The photos are safe and she gets fresh air.',
    comments: [
      { by: 'dieter', text: 'As a sailor I can tell you: the clouds today are full. Better wait until tomorrow.' },
    ],
  },
  {
    id: 9, by: 'harold', time: 'Yesterday', likes: 33, img: 'img/posts/scales.jpg', emoji: '⚖️⚖️⚖️⚖️',
    caption: 'Four kitchen scales on a table',
    text: 'Bought a fourth kitchen scale. For calibration purposes. No further questions.',
    comments: [
      { by: 'brenda', text: 'Harold.' },
      { by: 'harold', text: 'Brenda.' },
    ],
  },
  {
    id: 10, by: 'gertrude', time: '2 days', likes: 245, img: 'img/posts/grandkids.jpg', emoji: '👵🧣🧒',
    caption: 'A grandmother with grandchildren in hand-knitted scarves',
    text: 'Grandchildren 1 and 2 with their new scarves! Only four more scarves to go.\nGrandchild number 6 was born in 2019. I knit slowly.',
    comments: [
      { by: 'peggy', text: 'Gorgeous!! Forward this to 10 friends for good luck!!' },
      { by: 'joyce', text: 'Lovely, Gertrude. 💛' },
    ],
  },
  {
    id: 11, by: 'walter', time: '3 days', likes: 58,
    text: 'It is 23 degrees today. I am wearing a cardigan. Someone has to.',
    comments: [
      { by: 'dieter', text: '23 degrees and a light breeze from the south-west, 3 Beaufort. Cardigan is correct.' },
    ],
  },
  {
    id: 12, by: 'dieter', time: '4 days', likes: 19,
    text: 'Interesting fact: the number of people aged 65+ in Germany has grown by about a third since 2000. ' +
          'That is why all the advertising here is now for hearing aids and river cruises. Coincidence? I think not.',
    comments: [
      { by: 'kenji', text: 'In Japan it is even more. We are the market now, Dieter.' },
      { by: 'rosa', text: 'Finally someone wants us! 😄' },
    ],
  },
];

// Sponsored content. `why` is what the advertiser targeted (for "Why am I seeing this ad?").
const ADS = [
  {
    id: 'hearing', brand: 'SonicSilver Hearing', url: 'sonicsilver.example', img: 'img/ads/hearing.jpg', emoji: '👂🎵',
    text: 'New: hearing aids with Bluetooth and "selective hearing" mode. Hear the birds. Not the neighbour\'s leaf blower.',
    headline: 'Try them free for 30 days', cta: 'Learn more',
    why: 'Age 60-65+ · Germany, Austria, Switzerland · Interests: Classic rock, Birdwatching',
  },
  {
    id: 'cruise', brand: 'GrandCruise', url: 'grandcruise.example', img: 'img/ads/cruise.jpg', emoji: '🚢🍤',
    text: '14 nights. 9 buffets. 0 stairs. Our ships have more elevators than passengers.',
    headline: 'Early-booking discount: 20 % off', cta: 'Book now',
    why: 'Age 55-65+ · Canada, USA, United Kingdom · Interests: Cruises, Early-bird dinner specials',
  },
  {
    id: 'kneeler', brand: 'KneelEasy', url: 'kneeleasy.example', img: 'img/ads/kneeler.jpg', emoji: '🌱🧎',
    text: 'The garden kneeler with handles. Getting down is easy. Getting up is now also easy.',
    headline: 'KneelEasy Pro - 39.99 €', cta: 'Shop now',
    why: 'Age 50-65+ · All countries · Interests: Gardening',
  },
  {
    id: 'phone', brand: 'BigButton Mobile', url: 'bigbutton.example', img: 'img/ads/phone.jpg', emoji: '📱🔢',
    text: 'The BigButton 3000: buttons so large you can find them without your glasses. Ringtone so loud the neighbours pick up.',
    headline: 'Now with an even bigger "call grandson" button', cta: 'Shop now',
    why: 'Age 65+ · Europe & Central Asia · Interests: Technology (mostly asking for help)',
  },
  {
    id: 'glasses', brand: 'Readers Galore', url: 'readersgalore.example', img: 'img/ads/glasses.jpg', emoji: '👓👓👓',
    text: 'Reading glasses in packs of 5: one for the kitchen, one for the car, one for the bedroom and two for on top of your head.',
    headline: '5 pairs for 19.99 €', cta: 'Shop now',
    why: 'Age 50-65+ · All countries · All interests',
  },
  {
    id: 'demography', brand: 'Rostock Summer School of Demography', url: 'demography-school.example',
    img: 'img/ads/demography.jpg', emoji: '📈👵',
    text: 'Ever wondered why statisticians are suddenly so interested in you? Learn how population ageing works - ' +
          'and why your Connectly profile is "digital trace data".',
    headline: 'Free online course for the curious', cta: 'Sign up',
    why: 'Age 50-65+ · Germany · Interests: Demography (a very small audience!)',
  },
];

// shown as a sponsored post that leads to the Ads Manager
const HOUSE_AD = {
  id: 'house', brand: 'Connectly for Business', url: 'connectly / ads manager', img: 'img/ads/advertise.jpg', emoji: '📣💶',
  text: 'Reach millions of people who actually read the whole ad. Target by country, gender, age and interests - ' +
        'and see your potential audience before you pay a cent.',
  headline: 'Create your first ad in 5 minutes', cta: 'Open Ads Manager', href: 'ads.html',
  why: 'You are logged in. That is all it takes.',
};
