---
title: Händelser
description: Nyheter och berättelser från Alingsås Ju-Jutsuklubb.
permalink: "/foreningen/aktuellt/"
category: Föreningen
---

{% assign posts = site.handelser | sort: "date" | reverse %}
{% if posts.size > 0 %}
<ul class="news-list">
  {% for post in posts %}
  <li>
    <span><time datetime="{{ post.date | date_to_xmlschema }}">{% include swedish-date.html date=post.date %}</time></span>
    <h2><a href="{{ post.url | relative_url }}">{{ post.title | escape }}</a></h2>
    <p>{{ post.description | escape }}</p>
  </li>
  {% endfor %}
</ul>
{% else %}
<p>Det finns inga publicerade händelser just nu. Titta gärna tillbaka snart.</p>
{% endif %}