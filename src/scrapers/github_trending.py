"""GitHub trending repositories source.

Uses the GitHub search API (no token required, but a token raises the rate
limit) to find recently created repositories that already accumulated a
meaningful number of stars and forks. The fork floor is what separates real
projects from star-farmed repositories, which routinely collect hundreds of
stars with almost no forks.

The query window controls freshness: ``daily`` looks at the last three days,
``weekly`` at the last week, and ``monthly`` at the last month.
"""

import logging
import re
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import List, Optional

import httpx

from ..models import ContentItem, GitHubTrendingConfig, SourceType
from .base import BaseScraper, FetchResult

logger = logging.getLogger(__name__)


class GitHubTrendingScraper(BaseScraper):
    """Scraper for recently created, high-momentum GitHub repositories."""

    SEARCH_URL = "https://api.github.com/search/repositories"
    WINDOW_DAYS = {"daily": 3, "weekly": 7, "monthly": 30}
    REPO_URL_RE = re.compile(
        r"https?://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)", re.IGNORECASE
    )
    HISTORY_DAYS = 8
    HEADERS = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "Horizon-Daily",
        "X-GitHub-Api-Version": "2022-11-28",
    }

    def __init__(
        self,
        config: GitHubTrendingConfig,
        http_client: httpx.AsyncClient,
        token: Optional[str] = None,
        history_dir: Optional[Path] = None,
    ):
        """Initialize scraper.

        Args:
            config: GitHub trending source configuration
            http_client: Shared async HTTP client
            token: Optional GitHub token for a higher search rate limit
            history_dir: Directory holding past digest markdown files, used to
                avoid re-featuring a repository the reader already saw
        """
        super().__init__(config, http_client)
        self.cfg: GitHubTrendingConfig = config
        self.token = token
        self.history_dir = Path(history_dir) if history_dir else None

    async def fetch(self, since: datetime) -> FetchResult:
        """Fetch trending repositories for the configured window."""
        result = FetchResult()
        if not self.cfg.enabled:
            return result

        languages = [lang for lang in (self.cfg.languages or []) if lang]
        if languages:
            for lang in languages:
                await result.collect(lang, self._fetch_language(lang))
        else:
            await result.collect("all", self._fetch_language(None))

        seen: set[str] = set()
        items: List[ContentItem] = []
        for item in result.items:
            if item.id in seen:
                continue
            seen.add(item.id)
            items.append(item)

        items = self._drop_recently_featured(items)
        items.sort(key=lambda i: i.metadata.get("total_stars", 0), reverse=True)
        result.items = items[: self.cfg.max_items]
        return result

    def _recently_featured(self) -> set[str]:
        """Collect repo names already shown in the last few daily digests."""
        if not self.history_dir or not self.history_dir.is_dir():
            return set()

        cutoff = datetime.now(timezone.utc).date() - timedelta(days=self.HISTORY_DAYS)
        featured: set[str] = set()
        for path in self.history_dir.glob("horizon-*.md"):
            parts = path.stem.split("-")
            try:
                published = date(int(parts[1]), int(parts[2]), int(parts[3]))
            except (IndexError, ValueError):
                continue
            if published < cutoff:
                continue
            try:
                text = path.read_text(encoding="utf-8")
            except OSError:
                continue
            for match in self.REPO_URL_RE.finditer(text):
                featured.add(match.group(1).lower())
        return featured

    def _drop_recently_featured(self, items: List[ContentItem]) -> List[ContentItem]:
        """Skip repositories that appeared in a digest within the history window."""
        featured = self._recently_featured()
        if not featured:
            return items

        kept = [
            item
            for item in items
            if str(item.metadata.get("repo", "")).lower() not in featured
        ]
        dropped = len(items) - len(kept)
        if dropped:
            logger.info(
                "GitHub Trending: skipped %d repos already featured in recent digests",
                dropped,
            )
        return kept

    def _query(self, language: Optional[str]) -> str:
        """Build the GitHub search query for one language."""
        days = self.WINDOW_DAYS.get(self.cfg.window, 3)
        created_after = (datetime.now(timezone.utc) - timedelta(days=days)).date()
        parts = [
            f"created:>={created_after.isoformat()}",
            f"stars:>={self.cfg.min_stars}",
            f"forks:>={self.cfg.min_forks}",
        ]
        if language:
            parts.append(f"language:{language}")
        return " ".join(parts)

    async def _fetch_language(self, language: Optional[str]) -> List[ContentItem]:
        """Run one search request and convert the results."""
        headers = dict(self.HEADERS)
        if self.token:
            headers["Authorization"] = f"Bearer {self.token}"

        response = await self.client.get(
            self.SEARCH_URL,
            params={
                "q": self._query(language),
                "sort": "stars",
                "order": "desc",
                "per_page": max(1, min(50, self.cfg.max_items * 4)),
            },
            headers=headers,
            timeout=30.0,
        )
        response.raise_for_status()
        payload = response.json()

        items: List[ContentItem] = []
        for repo in payload.get("items", []):
            full_name = repo.get("full_name") or ""
            if full_name.count("/") != 1:
                continue

            stars = int(repo.get("stargazers_count") or 0)
            forks = int(repo.get("forks_count") or 0)
            description = (repo.get("description") or "").strip()
            primary_language = repo.get("language") or (language or "Unknown")
            topics = [t for t in (repo.get("topics") or []) if isinstance(t, str)]

            content_lines = [
                f"Trending GitHub repository: {full_name}",
                f"Stars: {stars:,}",
                f"Forks: {forks:,}",
                f"Primary language: {primary_language}",
            ]
            if topics:
                content_lines.append(f"Topics: {', '.join(topics[:8])}")
            if description:
                content_lines.append("")
                content_lines.append(description)

            items.append(
                ContentItem(
                    id=self._generate_id(SourceType.GITHUB_TRENDING.value, "trending", full_name),
                    source_type=SourceType.GITHUB_TRENDING,
                    title=f"{full_name} (+{stars:,}⭐)",
                    url=repo.get("html_url") or f"https://github.com/{full_name}",
                    content="\n".join(content_lines),
                    author=full_name.split("/")[0],
                    published_at=datetime.now(timezone.utc),
                    profile=self.cfg.profile,
                    metadata={
                        "repo": full_name,
                        "total_stars": stars,
                        "forks": forks,
                        "primary_language": primary_language,
                        "description": description,
                        "topics": topics,
                        "window": self.cfg.window,
                        "category": self.cfg.category,
                    },
                )
            )
        return items
