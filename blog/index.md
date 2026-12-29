---
layout: default
title: Blog
description: Papers for people who build apps, and for their lawyers. What EU, UK and US law asks of an app, screen by screen, with India at the end.
---

<section class="section reveal">
<div class="mg">
  <p class="note"><span class="n">01</span>Blog</p>
  <div>
    <h2>Legal before launch</h2>
    <p class="lede">Papers for people who build apps, and for their lawyers. What EU, UK and US law
    asks of an app, screen by screen, with India at the end. The Primer explains how the AI itself
    works, from zero.</p>
    <ul class="issue-list">
      {% for post in site.posts %}
      <li>
        <p class="issue-meta">{{ post.date | date: "%-d %B %Y" }}</p>
        <a class="issue-title" href="{{ post.url | relative_url }}">{{ post.title }}</a>
        <p class="issue-summary">{{ post.description }}</p>
      </li>
      {% endfor %}
    </ul>
    <p class="muted small">New papers go out first in the LinkedIn newsletter Legal Before Launch. The first five Primers went out by email, in September and October 2026.
    General information, not legal advice.</p>
  </div>
</div>
</section>
