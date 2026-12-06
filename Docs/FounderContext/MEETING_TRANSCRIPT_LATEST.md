# Latest OnYou Meeting — Source Transcript

**Source:** `Pasted text(3).txt`, received 2026-12-06.
**Transcript note:** The following is the original speech-to-text content, preserved verbatim. It has no speaker labels and contains transcription errors. The meeting date is not explicitly spoken in the recording.

---

One Piece is actually recording. Actually trying on, seeing how it looks on your body, just design, no fitting. Then there's actually seeing the fitting, like how it'll be too big here, too small here, whatever.

Those are the two main things. Getting it to the look is really easy. We could even do that with AI, and we'd get the same exact results. But the harder part is doing the fitting, right?

There are two portions to the fitting. I'm just doing this just so thinking out loud, right? The first portion is scanning your body. But then here's another thing. Obviously wearing clothes. No one's getting naked to take a scan. That's not possible. It's going to be wrong, right? It's going to be like, "This is not how my body is." My body is more defined, right?

I found some projects. Meta has some research about it. A lot of companies have published research, and there are different models out there that are able to make your body more uniform to a general shape.

I could be wearing a baggy shirt, and then even after the scan, based on my proportions, it would get a little closer to what my actual body is. Remember how Ben was also talking about the predictive modeling? I found something that does that as well. We could incorporate bits and pieces of this and that, right?

The second portion is the clothing, which might be easier because we'll get the pattern. The pattern will be really detailed. But now sewing it digitally, I did find a project on that, but I haven't looked into it.

How will it look? Because it needs to be good. You know what I'm saying? How the clothes would look? It needs to look like it'll look in real life. How it actually looks, exactly.

See that, I feel we could do if we. You know the thing that he gave us, that blue. The pattern that he's. I didn't see in detail, but just try making it.

You're talking about the pattern that he sent, right? I guess we will have to use that for sure. I'm sure there has to be some project online for this. Has to be. Has to be, like stitching it together.

If we can maybe get the material, the kind of material, if it's like silk or if it's like corduroy, then you can obviously tell how it'll drape and how stiff it'll be. Then there could be some nice user experience as well. If you move it a little bit, then it'll sway, that kind of thing, right?

Oh, you know what would be cool? I was just thinking like Arcteryx. I imagine you're trying on a rain jacket. Now you can turn on rain. You can see how the water is going to come off. That would be so cool.

That's sick. That's sick. Or things of that nature, right? Things like that.

Obviously, step 3. But okay. That's a pretty decent roadmap, I think. Now let me just see what it does, if anything.

The model responded. I just wanted to compare both of our things and out of multiple criteria, which one to keep and merge to the final and then work from there, right? It said. Wait. There's a little discrepancy in the way that. I think we need to discuss this one.

Let's say I'm getting scanned. How is that going to work? Will I be setting my phone somewhere and then it'll have spoken to you? That's what you built? Or will it be another guy who's holding it and then you just do whatever you have to do?

I think we keep the phone stationary, right? We could, but that's going to be. I feel like. I don't know. I'm against it, but only because that's going to be a little. It's going to be difficult, bro, because the thing is, you could keep the phone at different levels, and I think it would capture your thingy a little different. Like it captures your avatar wrong.

If I could put more on the phone, then you'd have to put. You'd have to have someone measure and put. That's going to be way too much. Hard. It's hard.

Realistically, it's way easier to just have another person hold it for you. Anyone who's actually buying something like this, they're going to have someone else, girlfriend, wife, brother, sister, store owner. Literally, whoever's wanting you to use this product is going to help you do that, right?

I feel like we could do Helper first. Helper first or self-guided. Or tell them. Because low-key, it's hella inconvenient. Because if you had a tripod, you set it up, it's going to miss your legs and stuff. Exactly.

Then what? You have to move it down, move it up. No one's doing all that, right? No one's doing that.

Let's do Helper first right now, and then let's have a beta version of Spoken Cues, but just not maintaining it. It's there just to be there. Formality.

The next thing it's saying is the scan reliability. It said your version had better pause, cancel, retake handling.Let's see what else. 3D box and haptics. Just that bounding box. I love the whole UI. It was beautiful.

I don't know. I think both of our versions had it. Let's just keep that.

Then Avatar and Closet. Both of us are the same in there. Pattern-derived garment adds this. You built that one. Perfect. Studio cloth manufacturing. Perfect. You are supposed to build that. Wow. You actually built a lot, bro.

I worked on the other side of it. Oh, okay. Perfect.

Let's do this. Also, right now, we're doing with LiDAR. What I noticed is the way LiDAR measures it. For the iPhone ones, it gives you a box of 50 dots, and it measures the distance of the dots.

The issue with the dots is that since we don't have a huge industrial-grade LiDAR, it's gonna be very low poly, scan. Right? If we wanted a higher poly, I don't know. I'm not sure, but my understanding is that if we were to use an image-based model (literally just a transformer-based image model you take a photo of, and it just estimates the depth on a heat map), I think I showed you that one once.

Every company is out there making better ones every day. Apple released one, I think, a few weeks ago, and it's really good. Best right now. But obviously, in a week, there'll be a better one. We could always switch it out. That one might be interesting to test out.

I'm thinking I might test it and see if that can give us, because that scanning process will be this super easy, and you won't have to have independent helper might be workable. You don't have to go in circles then. Exactly. You will still have to frighten back. You'll still have to go in circles, but it will be super simple. Just spin around 30 seconds. Then we just, because the video is literally just a lot of photos, right? Back to back. If we just pull a photo every 3 seconds, we'll get a really detailed scan.

Competition cost will be 0. Everything can run on the model on the phone because it's an Apple model, so it's meant to run on the phones. If we can get that to work, we're set.

Now a moat of the business becomes that over time with more data, we build the best, best, best depth model for humans. That could also be a thing. Also, you wouldn't use any phone with a camera. The only thing would be if the model can run locally. If not, it's on cloud. Doesn't matter. I think we should definitely test that out.

Also, I'm recording this whole thing, so the model has lots of context. For the meetings too. I was doing a little bit, but only records my voice, so it's pretty useless. Bro, every time I'm in the meeting, I'm thinking, "Oh, I'm gonna get an AI notetaker. I'm gonna get some AI notetaker." I just don't do it. I'm gonna get it now.

But that's pretty good. Anything else? I think for now, that's it. We'll build the beta model, but that's not the main part. The main part is the actual. Was this still a circle? But we'll check in the heat map.

I'll look into it. Maybe somebody's already done a project like this. Bro, I was just looking to so much open-source stuff. People just be making stuff and putting it on for free. I should give up to Look. We could just use that. Literally, 10 different things use them. Know? No. It's all free and allow. It's chill.

But app experience. There has to be accounts. That's pretty base. There has to be accounts for sure. Some sort of account-based system.

When you open the app, what should the first thing you see be, given that you already have a scan? Given you already have a scan, what's the first thing you see? You can see your avatar. See your avatar with maybe a different selection of clothing. Right? From the store. Or just in general, because that should be.

There are different portions. Some parts of the product work for the enterprise customers, and some work for the users. The user obviously cares how what's gonna look best for me, and then I can say, "Your top picks maybe." But I feel like that's good.

That's an advertising model too. Perfect. I wanna see how it. What if you could do a scroll thing? You scroll, and then it's your avatar wearing a different outfit. The score, and it keeps changing it. You're wearing a different outfit. We got you to do that.

There's a hot button. You wanna buy it, and then you just buy it through the app. Because the scrolling gets you. Right? This looks so good. Share it to Instagram. Share it to TikTok, whatever, on the whole thing. Super long term, but it's a direction. That is good. That is actually good.

I was thinking Closet, and that's what the AI called it. It's a great idea. Cost me a call Closet. Two options. Do you wanna just keep it like a normal list of. Or do you want to do an actual graphic, like a closet and hangers, a whole thing? We could try that. I think if we bump it up to max or something and try, it'll do a good one. You can swip through your closet and it'll just be a whole thing, right? It'd be so cool. That's sick, bro.

Now, new user experience. What should the onboarding look like? You just downloaded the app. It's coming in 10 minutes. Eat this.

New user. I was scrolling X, and my whole feed is just like this kind of stuff, like apps, right? A lot of people just keep posting, "Ayush, the food is here." A lot of people just keep posting app onboarding. I found really cool ones. I'll send you some screenshots.

But I'm thinking, based on information-wise, what do we need from the user? You just downloaded the app. Maybe I'm thinking, obviously, your name. I feel like name is good because then we can personalize every step after that. It gets people hooked into the process.

We'll have the name, right? Then it's here, what kind of. Just simple information, I guess. What else? I mean, I guess they start to scan after that. Nah, there has to be a little more, I feel like, because we might have them make an account, obviously.

After account, they have to include their height and stuff, no? I'm thinking this is first install. You just downloaded the app.

Then I guess basic information, like you said, and then they create or they created the account. See, it could take them onto a store, or it could say, "Launch them into a store." Imagine just launch them into a store. Like a sets avatar. There's already a mock avatar.

We could do the scrolling thing. They could say, "Build your own avatar," or something. Get people to see the value of scanning themselves. See how it works. Perfect.

Let's do that then. Your name, made an account, and the account would have all the whatever is needed, email address, verifying the whole thing. What else? Why does everyone want to message me right now? What else? I feel like that's it. Let's not overcomplicate it for them. That's fine for now.

Which portions do you want to build, and what should I build, so that when we're merging, it's just a quick merge like that? If you want, you could just ask your thing right now to split it. We could just do it from there. Give a split on these tasks. On your side? Okay. All real-life camera testing will be on my side, and everything that doesn't require that will be on Ansh's side. Scope-wise, what do you want to have now in MVP? Because we talked about scrolling things, but some extensive we probably won't be able to build. But we have time, actually, to be honest. We do have time, yeah. At least let's say today and tomorrow. That's a decent amount of time. It's the AI doing the work anyways.

What are we thinking? For new users, we could get that creating account part. Hopefully we could get on the closet a little bit. You think?

Heat map, realistically, we'll do after we break store time. I think bare-bones portions will be nailing the scan of the body. That's the highest priority.

I feel like what we have going right now, LiDAR, let's keep perfecting that, keep going. But I feel like it might plateau out. If we come to a point where it's just not good enough, then we can try doing the image-based model, if it gets there.

Second priority is going to be getting the pattern to piece of clothing, clothing on person, and that's it. This flow, if we can build it, and accounts is really easy. It shouldn't take more than 30 minutes.

It's these three or four things, if we can get down, that's a good MVP: pattern, trying on, and that's it. Having some more accounts, so some sort of backend, right? I recorded all this. I'll push it even to GitHub so your model has the context. See you, bro. Bye. 