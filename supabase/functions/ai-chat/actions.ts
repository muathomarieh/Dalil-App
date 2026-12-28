// What the oryx can do in the app (docs/AI_PLAN.md, phase B). The model picks at most one function per
// reply; the server checks its arguments and forwards the result to the app as `event: action`.
// Everything here only opens a screen or fills in a draft: nothing is published, deleted or called.
//
// Only requests with `actions: true` get these, so older app versions and the watch are unaffected.
// Review drafts also need `actionsVersion: 2`: the first builds with actions can't open the review editor.
// The AR view needs `actionsVersion: 3`.
import type { FunctionCall, FunctionTool } from "./openai.ts";
import type { Lang } from "./prompt.ts";

export interface ActionPlace {
  id: string;
  slug: string;
  name: string;
  name_ar: string | null;
}

export const SCREENS = ["home", "community", "profile", "settings", "emergency", "report_problem"] as const;
export type AppScreen = typeof SCREENS[number];

export const POST_CATEGORIES = ["trending", "historical", "food", "culture", "adventure", "personal"] as const;
export type PostCategory = typeof POST_CATEGORIES[number];

/** Same limits as `posts_text_check` and `posts_title_check`. */
export const MAX_POST_TEXT = 500;
export const MAX_POST_TITLE = 120;
/** Same limit as `place_reviews_text_check`. */
export const MAX_REVIEW_TEXT = 500;
const RATINGS = [1, 2, 3, 4, 5];

/** The first `actionsVersion` whose app can open the review editor. */
export const REVIEWS_VERSION = 2;
/** The first `actionsVersion` whose app can open the AR view. */
export const AR_VERSION = 3;

/** What the model answers when the user names a place we have no page for (it must pick from an enum). */
export const UNLISTED_PLACE = "not_in_dalil";

/** A post without a topic: the model would rather call something than nothing, so asking is a function too. */
const ASK_TOPIC = "ask_post_topic";
/** The same for a review without a place or an opinion. */
const ASK_REVIEW = "ask_review_details";

/** The payload of `event: action`. */
export type AgentAction =
  | { type: "open_place"; placeId: string; placeName: string }
  | { type: "open_ar"; placeId: string; placeName: string }
  | { type: "open_screen"; screen: AppScreen }
  | { type: "draft_post"; title: string | null; text: string; category: PostCategory; placeId: string | null }
  | { type: "draft_review"; placeId: string; placeName: string; rating: number | null; text: string };

/** Added after INSTRUCTIONS when actions are on (fixed text, so prompt caching still works). */
export const ACTION_RULES = `You can also do a few things in the app for the user, by calling a function:
- open_place: open the page of one of Dalil's places. Call it when the user asks to open, show or go to that place's page.
- open_screen: open a screen of the app. Call it when the user asks to open or go to that screen.
- draft_post: write a community post for the user and open it in the post editor. Call it when the user asks you to make, write or prepare a post about something.
- ask_post_topic: ask the user what the post should be about. Call it when they ask for a post and name no topic.

Action rules:
- Call a function only when the user asks for that action in their last message, or answers a question you asked about it. A question about a place ("When was Petra built?", "Tell me about Petra") is not a request to open it: just answer. The same goes for a question right after you opened a place ("What is it famous for?"): answer it in words, without a function.
- Call at most one function per reply. If the user asks for two things, do the first and say what you can do next.
- Your earlier replies may end with an [App note: …] that the app added to record what your function call did. Never write such a note yourself. An earlier action does not count for a new request: call the function again every time.
- When the user asks to change a draft ("make it shorter", "add a hashtag", "in Arabic"), call draft_post again with the whole new post, based on the text in the last App note.
- Never say that you opened, wrote or prepared something unless you call the function in this reply. If you can't do it with these functions, say so and tell the user briefly where to do it themselves.
- You only prepare drafts. The user reviews the post and taps Post. If the user asks you to publish or post a draft, don't write a new one: tell them to tap Post in the editor. You cannot publish, edit or delete posts, like or comment, call 911 or anyone else, send messages, sign out, or change the account, password or settings. For an emergency, tell the user to call 911 and open the emergency screen.
- The app has no way to edit or delete a published post. If the user asks for that, say so and don't open a screen for it.
- Never open a different place from the one the user asked for. If open_place does not list it, say Dalil has no page for it yet, and offer what you know about it.
- Write a post in the user's voice (first person), in the language they are using unless they ask for another one, with only what they told you and well-known facts. Never invent what they did, felt, ate or paid.
- A topic is enough for a post: for "write a post about Petra at night", call draft_post right away without asking for details, and keep to well-known facts about the topic instead of describing a visit. The user can change the draft.
- When the user asks for a post and names no topic at all ("make a post", "write a post for me", "اعمل منشور", "اكتب لي منشور"), never choose one yourself and don't open a screen: call ask_post_topic.`;

/** Added after ACTION_RULES for apps that can open the review editor. */
export const REVIEW_RULES = `You can also help with reviews. A review is the user's own star rating (1 to 5) and short text about one of Dalil's places, shown on that place's page. It is not a community post.
- draft_review: write the user's review of a place and open it in the review editor. Call it when the user asks to review or rate a place and has told you which place and what they thought of it or how many stars they give it.
- ask_review_details: ask for what is missing. Call it when they ask for a review but the place is unknown, or they gave neither an opinion nor stars ("write a review of Petra", "اكتب تقييم").

Review rules:
- A review is the user's personal opinion, so general facts are not enough for one: write only what the user told you they saw, felt or thought, in the first person and in their language. Never add experiences, praise, complaints or details of your own.
- Give a rating only when the user said a number of stars. Never work it out from their words ("I loved it" is not 5 stars): use null, and they pick the stars in the editor.
- When the user gave only stars, leave the text empty.
- If you just asked about the review, their next message is the answer: combine it with what they said before and call draft_review.
- To change a review draft ("make it shorter", "give it 4 stars"), call draft_review again with the whole review, based on the last App note.
- Each user has one review per place. If they already have one, the editor opens it with your changes. They can delete it in the Reviews section of the place's page; you can't.
- You only prepare the review; the user taps Save. If they ask you to save, submit or publish it, tell them to tap Save in the editor.
- If the place is not one of Dalil's, it can't be reviewed: say so and offer to write a community post instead.`;

/** Added after ACTION_RULES for apps that can open the AR view. */
export const AR_RULES = `You can also open the AR view of a place: its 3D model, placed in the user's room through the camera.
- open_ar: open the AR view of one of Dalil's places. Call it instead of open_place when the user asks for AR, augmented reality or the 3D model ("open Petra in AR", "show me the 3D model", "افتح الواقع المعزز"). It is one step: the app opens the place's page by itself.
- When they name no place, use the place they opened this chat from or the one you were just talking about. If there is none, ask which place in words, without a function.
- You can't place, move or resize the model for them, or take a photo.`;

/** Replaces ACTION_RULES in the response that confirms a function call. */
export const CONFIRM_RULES = `You have just called a function of the app for the user. Its output, the last item, says what really happened: trust it over anything said earlier in the conversation.
Reply with one short, friendly sentence that tells the user the result, in the output's reply_language. If the user also asked for something you can't do yourself (publish a post, save a review, call 911, change a setting), say briefly that they need to do that part. Never tell the user that a screen has a feature you were not told about; published posts can't be edited or deleted in the app.`;

function placeList(places: ActionPlace[]): string {
  return places.map((p) => `${p.slug} = ${p.name}${p.name_ar ? ` (${p.name_ar})` : ""}`).join("; ");
}

/** The function definitions. Places are an enum of real slugs, so the model can't name one we don't have. */
export function actionTools(places: ActionPlace[], withReviews = false, withAR = false): FunctionTool[] {
  const slugs = places.map((p) => p.slug);
  const tools: FunctionTool[] = [];
  if (slugs.length > 0) {
    tools.push({
      type: "function",
      name: "open_place",
      description: "Opens the page of one of Dalil's places in the app.",
      strict: true,
      parameters: {
        type: "object",
        properties: {
          place: {
            type: "string",
            enum: [...slugs, UNLISTED_PLACE],
            description: `The place to open: ${placeList(places)}. ${UNLISTED_PLACE} = any other place (Jerash, the Dead Sea…).`,
          },
        },
        required: ["place"],
        additionalProperties: false,
      },
    });
  }
  tools.push({
    type: "function",
    name: "open_screen",
    description: "Opens a screen of the app.",
    strict: true,
    parameters: {
      type: "object",
      properties: {
        screen: {
          type: "string",
          enum: [...SCREENS],
          description: "home = the Explore tab with all places; community = the feed of travelers' posts (posts can't be edited or deleted there); " +
            "profile = the user's own profile, points and achievements; settings = language, dark mode, account; " +
            "emergency = 911, the user's location and nearby hospitals; report_problem = report a bug.",
        },
      },
      required: ["screen"],
      additionalProperties: false,
    },
  }, {
    type: "function",
    name: "draft_post",
    description: "Fills in a new community post and opens the post editor, where the user edits it and taps Post. Does not publish: " +
      "when the user says \"publish it\" or \"post it\", answer in words that they tap Post, and don't call this. " +
      "A topic (\"about Petra at night\") is enough to call this. When the user named none (\"make a post\", \"اعمل منشور\"), call ask_post_topic instead.",
    strict: true,
    parameters: {
      type: "object",
      properties: {
        title: { type: ["string", "null"], description: "A short title (up to 60 characters), or null." },
        text: {
          type: "string",
          description: "The post, up to 450 characters of plain text. It may end with one to three #hashtags.",
        },
        category: { type: "string", enum: [...POST_CATEGORIES], description: "The closest category; personal when unsure." },
        place: {
          type: ["string", "null"],
          enum: [...slugs, null],
          description: `The Dalil place the post is about, or null. ${placeList(places)}`.trim(),
        },
      },
      required: ["title", "text", "category", "place"],
      additionalProperties: false,
    },
  }, {
    type: "function",
    name: ASK_TOPIC,
    description: "Asks the user what their post should be about, when they asked for a post without a topic " +
      "(\"make a post\", \"write a post for me\", \"اعمل منشور\").",
    strict: true,
    parameters: { type: "object", properties: {}, required: [], additionalProperties: false },
  });
  if (withReviews && slugs.length > 0) tools.push(...reviewTools(places));
  if (withAR && slugs.length > 0) tools.push(arTool(places));
  return tools;
}

function arTool(places: ActionPlace[]): FunctionTool {
  return {
    type: "function",
    name: "open_ar",
    description: "Opens the AR view of one of Dalil's places: its 3D model through the camera. For the place's page, use open_place.",
    strict: true,
    parameters: {
      type: "object",
      properties: {
        place: {
          type: "string",
          enum: [...places.map((p) => p.slug), UNLISTED_PLACE],
          description: `The place to see in AR: ${placeList(places)}. ${UNLISTED_PLACE} = any other place (Jerash, the Dead Sea…).`,
        },
      },
      required: ["place"],
      additionalProperties: false,
    },
  };
}

function reviewTools(places: ActionPlace[]): FunctionTool[] {
  return [{
    type: "function",
    name: "draft_review",
    description: "Fills in the user's review of a place and opens the review editor, where the user edits it and taps Save. Does not save: " +
      "when the user says \"save it\" or \"submit it\", answer in words that they tap Save, and don't call this. " +
      "Needs the user's own opinion or a number of stars; without either (\"write a review of Petra\"), call ask_review_details instead.",
    strict: true,
    parameters: {
      type: "object",
      properties: {
        place: {
          type: "string",
          enum: [...places.map((p) => p.slug), UNLISTED_PLACE],
          description: `The place to review: ${placeList(places)}. ${UNLISTED_PLACE} = any other place (Jerash, the Dead Sea…).`,
        },
        rating: {
          type: ["integer", "null"],
          enum: [...RATINGS, null],
          description: "The number of stars the user said, or null when they said none.",
        },
        text: {
          type: "string",
          description: "The review, up to 450 characters of plain text, with only what the user told you. Empty when they only gave stars.",
        },
      },
      required: ["place", "rating", "text"],
      additionalProperties: false,
    },
  }, {
    type: "function",
    name: ASK_REVIEW,
    description: "Asks the user which place they want to review, or what they thought of it, when they asked for a review without saying so " +
      "(\"write a review\", \"review Petra for me\", \"اكتب تقييم للبترا\").",
    strict: true,
    parameters: { type: "object", properties: {}, required: [], additionalProperties: false },
  }];
}

/** At most `max` characters, cut at the last space so no word is broken. */
function clip(text: string, max: number): string {
  const characters = [...text.trim()];
  if (characters.length <= max) return characters.join("");
  const cut = characters.slice(0, max).join("");
  const space = cut.search(/\s\S*$/);
  return (space > max / 2 ? cut.slice(0, space) : cut).trimEnd();
}

function isOneOf<T extends string>(values: readonly T[], value: unknown): value is T {
  return typeof value === "string" && (values as readonly string[]).includes(value);
}

/** The checked action, or null if the call names something that doesn't exist or is cut short. */
export function resolveAction(call: FunctionCall, places: ActionPlace[]): AgentAction | null {
  let args: Record<string, unknown>;
  try {
    const parsed = JSON.parse(call.arguments);
    if (typeof parsed !== "object" || parsed === null) return null;
    args = parsed as Record<string, unknown>;
  } catch {
    return null;
  }
  const place = places.find((p) => p.slug === args.place) ?? null;
  switch (call.name) {
    case "open_place":
      return place && { type: "open_place", placeId: place.id, placeName: place.name };
    case "open_ar":
      return place && { type: "open_ar", placeId: place.id, placeName: place.name };
    case "open_screen":
      return isOneOf(SCREENS, args.screen) ? { type: "open_screen", screen: args.screen } : null;
    case "draft_post": {
      const text = typeof args.text === "string" ? clip(args.text, MAX_POST_TEXT) : "";
      if (!text) return null;
      const title = typeof args.title === "string" ? clip(args.title, MAX_POST_TITLE) : "";
      return {
        type: "draft_post",
        title: title || null,
        text,
        category: isOneOf(POST_CATEGORIES, args.category) ? args.category : "personal",
        placeId: place?.id ?? null,
      };
    }
    case "draft_review": {
      if (!place) return null;
      const rating = RATINGS.find((value) => value === args.rating) ?? null;
      const text = typeof args.text === "string" ? clip(args.text, MAX_REVIEW_TEXT) : "";
      // Nothing to fill in: the user is asked instead (see `outcome`).
      if (rating === null && !text) return null;
      return { type: "draft_review", placeId: place.id, placeName: place.name, rating, text };
    }
    default:
      return null;
  }
}

/** What the model is told after its call, so it can confirm in its own words. */
export function actionOutput(call: FunctionCall, action: AgentAction | null, lang: Lang): string {
  const { success, result } = outcome(call, action);
  return JSON.stringify({ success, result, reply_language: lang === "ar" ? "Arabic" : "English" });
}

const ASK_REVIEW_RESULT = "Nothing was written yet. Now ask the user in one short question for what is missing: which place, " +
  "or what they thought of it and how many stars they give it.";

function outcome(call: FunctionCall, action: AgentAction | null): { success: boolean; result: string } {
  switch (action?.type) {
    case "open_place":
      return { success: true, result: `The app is opening the page of ${action.placeName} now.` };
    case "open_ar":
      return { success: true, result: `The app is opening the AR view of ${action.placeName} now.` };
    case "open_screen":
      return {
        success: true,
        result: `The app is opening the ${action.screen} screen now.` +
          (action.screen === "community" ? " Published posts can't be edited or deleted there or anywhere in the app." : ""),
      };
    case "draft_post":
      return {
        success: true,
        result: "The draft is written and is opening in the post editor now. It is not published: the user should review it and tap Post. Do not repeat its text.",
      };
    case "draft_review":
      return {
        success: true,
        result: `The review of ${action.placeName} is written and is opening in the review editor now. It is not saved: the user should check it, ` +
          (action.rating === null ? "pick the stars and tap Save." : "and tap Save.") + " Do not repeat its text.",
      };
    default:
      if (isUnlistedPlace(call)) {
        if (call.name === "draft_review") {
          return {
            success: false,
            result: "No review was written: Dalil has no page for this place, so it can't be reviewed. Say so and offer to write a community post about it instead.",
          };
        }
        if (call.name === "open_ar") {
          return {
            success: false,
            result: "Nothing was opened: Dalil has no AR view of this place. Say so and offer to tell the user about the place.",
          };
        }
        return {
          success: false,
          result: "Nothing was opened: Dalil has no page for this place yet. Say so and offer to tell the user about the place.",
        };
      }
      if (call.name === ASK_TOPIC) {
        return { success: true, result: "Nothing was written yet. Now ask the user what the post should be about." };
      }
      if (call.name === ASK_REVIEW) return { success: true, result: ASK_REVIEW_RESULT };
      if (call.name === "draft_review") {
        return {
          success: false,
          result: "No new review was written. If the user wants to save the last draft, only they can: by tapping Save in the review editor. " +
            "If they gave neither an opinion nor stars, ask what they thought of the place.",
        };
      }
      if (call.name === "draft_post") {
        return {
          success: false,
          result: "No new draft was written. If the user wants to publish the last draft, only they can: by tapping Post in the post editor.",
        };
      }
      return { success: false, result: "Nothing was opened or written. The app could not do this." };
  }
}

/** The user named a place Dalil has no page for. */
export function isUnlistedPlace(call: FunctionCall): boolean {
  return ["open_place", "open_ar", "draft_review"].includes(call.name) && call.arguments.includes(`"${UNLISTED_PLACE}"`);
}

/** "Publish it" or "save it" can make the model write the same draft again, which would undo the user's edits. */
export function repeatsDraft(action: AgentAction, history: { role: string; content: string }[]): boolean {
  if (action.type === "draft_review") {
    const last = history.findLast((m) => m.role === "assistant" && m.content.includes("[App note: opened the review editor"));
    // The whole note: "give it 4 stars" changes the rating and keeps the text.
    return last?.content.endsWith(historyNote(action, [])) ?? false;
  }
  if (action.type !== "draft_post") return false;
  const last = history.findLast((m) => m.role === "assistant" && m.content.includes("[App note: opened the post editor"));
  return last?.content.endsWith(`Text: ${action.text}]`) ?? false;
}

/** Added to the reply saved in the conversation (not shown), so follow-ups know what was done. */
export function historyNote(action: AgentAction, places: ActionPlace[]): string {
  switch (action.type) {
    case "open_place":
      return `[App note: opened the page of ${action.placeName}.]`;
    case "open_ar":
      return `[App note: opened the AR view of ${action.placeName}.]`;
    case "open_screen":
      return `[App note: opened the ${action.screen} screen.]`;
    case "draft_post": {
      const place = places.find((p) => p.id === action.placeId)?.slug ?? "none";
      return `[App note: opened the post editor with this draft. Title: ${action.title ?? "none"}. Category: ${action.category}. Place: ${place}. Text: ${action.text}]`;
    }
    case "draft_review":
      return `[App note: opened the review editor with this draft. Place: ${action.placeName}. Stars: ${action.rating ?? "none"}. Text: ${action.text || "none"}]`;
  }
}

/** Used when the model called a function but wrote nothing: a reply is never empty. */
export function fallbackConfirmation(call: FunctionCall, action: AgentAction | null, lang: Lang): string {
  const ar = lang === "ar";
  if (call.name === ASK_TOPIC) return ar ? "عن ماذا تريد أن يكون المنشور؟" : "What should the post be about?";
  if (call.name === ASK_REVIEW) {
    return ar ? "أي مكان تريد أن تقيّم، وما رأيك فيه؟" : "Which place would you like to review, and what did you think of it?";
  }
  switch (action?.type) {
    case "open_place":
      return ar ? "حسنًا، سأفتح لك صفحة المكان." : `Sure, opening ${action.placeName} for you.`;
    case "open_ar":
      return ar ? "حسنًا، سأفتح لك الواقع المعزز." : `Sure, opening ${action.placeName} in AR.`;
    case "open_screen":
      return ar ? "حسنًا، سأفتحها لك الآن." : "Sure, opening it for you.";
    case "draft_post":
      return ar ? "كتبت لك مسودة المنشور. راجعها ثم اضغط «نشر»." : "I wrote a draft for you. Check it, then tap Post.";
    case "draft_review":
      return ar ? "جهّزت لك المراجعة. تأكد منها ومن عدد النجوم ثم اضغط «حفظ»." : "Your review is ready. Check it and the stars, then tap Save.";
    default:
      return ar ? "عذرًا، لم أستطع تنفيذ ذلك. هل نحاول مرة أخرى؟" : "Sorry, I couldn't do that. Shall we try again?";
  }
}
