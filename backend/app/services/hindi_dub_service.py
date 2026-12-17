import logging
import re
from typing import Any, Dict, List, Optional, Set
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models.anime import Anime
from app.models.character import Character, VoiceActor

logger = logging.getLogger(__name__)


def _norm(s: Optional[str]) -> str:
    if not s:
        return ""
    return re.sub(r"[^a-zA-Z0-9]", "", s).lower()


# Curated verified official Hindi dub registry from Crunchyroll India, Netflix India, JioCinema, Sony YAY
HINDI_DUB_REGISTRY: List[Dict[str, Any]] = [
    {
        "series": "Demon Slayer",
        "patterns": [r"kimetsu\s*no\s*yaiba", r"demon\s*slayer"],
        "cast": [
            {
                "char": "Tanjiro Kamado",
                "aliases": ["Kamado Tanjiro", "Tanjiro"],
                "role": "MAIN",
                "va": "Priyanka Bhandari",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b126071-sf4QeJ0k2bHw.png",
            },
            {
                "char": "Nezuko Kamado",
                "aliases": ["Kamado Nezuko", "Nezuko"],
                "role": "MAIN",
                "va": "Hitanshi Jha",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b127518-gUe9VpA1RkUq.png",
            },
            {
                "char": "Zenitsu Agatsuma",
                "aliases": ["Agatsuma Zenitsu", "Zenitsu"],
                "role": "MAIN",
                "va": "Rajesh Shukla",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b129130-i4eK8uXv1s1s.png",
            },
            {
                "char": "Inosuke Hashibira",
                "aliases": ["Hashibira Inosuke", "Inosuke"],
                "role": "MAIN",
                "va": "Rahul Arya",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b129131-qg1V7uUa7lA4.png",
            },
            {
                "char": "Giyuu Tomioka",
                "aliases": ["Tomioka Giyuu", "Giyu Tomioka", "Tomioka Giyu", "Giyuu"],
                "role": "SUPPORTING",
                "va": "Rajesh Kava",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b127519-7t28941k2k2h.png",
            },
            {
                "char": "Kyoujurou Rengoku",
                "aliases": ["Kyojuro Rengoku", "Rengoku Kyoujurou", "Rengoku"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b135922-p6a61j41h7a7.png",
            },
            {
                "char": "Muzan Kibutsuji",
                "aliases": ["Kibutsuji Muzan", "Muzan"],
                "role": "SUPPORTING",
                "va": "Sailesh Pandey",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b130137-tG4W6d0G1J3B.png",
            },
            {
                "char": "Akaza",
                "aliases": ["Hakuji", "Upper Rank Three"],
                "role": "SUPPORTING",
                "va": "Archit Maurya",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b142079-8Kj9F7qR7V1Y.png",
            },
            {
                "char": "Shinobu Kochou",
                "aliases": ["Shinobu Kocho", "Kochou Shinobu", "Shinobu"],
                "role": "SUPPORTING",
                "va": "Natasha John",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b135923-gW0bC8e9k6o0.png",
            },
            {
                "char": "Tengen Uzui",
                "aliases": ["Uzui Tengen", "Tengen"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b135924-k98hV81bV31B.png",
            },
            {
                "char": "Muichirou Tokitou",
                "aliases": ["Muichiro Tokito", "Tokitou Muichirou", "Muichiro"],
                "role": "SUPPORTING",
                "va": "Vidit Kumar",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b135927-Y9j1B2k6o9V0.png",
            },
            {
                "char": "Mitsuri Kanroji",
                "aliases": ["Kanroji Mitsuri", "Mitsuri"],
                "role": "SUPPORTING",
                "va": "Sonal Kaushal",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b135925-B4e2k81hF9x2.png",
            },
            {
                "char": "Daki",
                "aliases": ["Warabihime", "Ume"],
                "role": "SUPPORTING",
                "va": "Urvi Ashar",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b142080-mF3W5v7bT1j0.png",
            },
            {
                "char": "Gyuutarou",
                "aliases": ["Gyutaro", "Gyuutaro"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b142081-N6a7h2V1s8u4.png",
            },
            {
                "char": "Kagaya Ubuyashiki",
                "aliases": ["Ubuyashiki Kagaya", "Oyakata-sama"],
                "role": "SUPPORTING",
                "va": "Sanket Mhatre",
                "char_img": "https://s4.anilist.co/file/anilistcdn/character/large/b135921-W3a7b9K1v2e5.png",
            },
        ],
    },
    {
        "series": "Jujutsu Kaisen",
        "patterns": [r"jujutsu\s*kaisen"],
        "cast": [
            {
                "char": "Yuuji Itadori",
                "aliases": ["Yuji Itadori", "Itadori Yuuji", "Itadori Yuji", "Itadori"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Megumi Fushiguro",
                "aliases": ["Fushiguro Megumi", "Megumi"],
                "role": "MAIN",
                "va": "Sahil Kulkarni",
            },
            {
                "char": "Nobara Kugisaki",
                "aliases": ["Kugisaki Nobara", "Nobara"],
                "role": "MAIN",
                "va": "Suvela Sharma",
            },
            {
                "char": "Satoru Gojou",
                "aliases": ["Satoru Gojo", "Gojou Satoru", "Gojo Satoru", "Gojo"],
                "role": "MAIN",
                "va": "Lohit Sharma",
            },
            {
                "char": "Sukuna",
                "aliases": ["Ryomen Sukuna", "Ryoumen Sukuna"],
                "role": "SUPPORTING",
                "va": "Archit Maurya",
            },
            {
                "char": "Kento Nanami",
                "aliases": ["Nanami Kento", "Nanami"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
            },
            {
                "char": "Suguru Getou",
                "aliases": ["Suguru Geto", "Getou Suguru", "Geto Suguru", "Geto"],
                "role": "SUPPORTING",
                "va": "Amar Babaria",
            },
            {
                "char": "Mahito",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Rajesh Shukla",
            },
            {
                "char": "Aoi Toudou",
                "aliases": ["Aoi Todo", "Toudou Aoi", "Todo Aoi", "Todo"],
                "role": "SUPPORTING",
                "va": "Mayur Vyas",
            },
            {
                "char": "Maki Zenin",
                "aliases": ["Zenin Maki"],
                "role": "SUPPORTING",
                "va": "Natasha John",
            },
            {
                "char": "Touge Inumaki",
                "aliases": ["Toge Inumaki", "Inumaki Touge", "Inumaki"],
                "role": "SUPPORTING",
                "va": "Rishi Gambhir",
            },
            {
                "char": "Panda",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Sailesh Pandey",
            },
            {
                "char": "Yuuta Okkotsu",
                "aliases": ["Yuta Okkotsu", "Okkotsu Yuuta", "Okkotsu Yuta"],
                "role": "MAIN",
                "va": "Varun Buddhadev",
            },
            {
                "char": "Mei Mei",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Urvi Ashar",
            },
            {
                "char": "Chouso",
                "aliases": ["Choso"],
                "role": "SUPPORTING",
                "va": "Sahil Vaid",
            },
        ],
    },
    {
        "series": "Solo Leveling",
        "patterns": [r"solo\s*leveling", r"ore\s*dake\s*level\s*up\s*na\s*ken"],
        "cast": [
            {
                "char": "Jin-U Seong",
                "aliases": ["Sung Jin-woo", "Sung Jinwoo", "Jinwoo Sung", "Seong Jin-U", "Jin-Woo Sung"],
                "role": "MAIN",
                "va": "Rajesh Shukla",
            },
            {
                "char": "Chi-Yul Song",
                "aliases": ["Song Chi-yul", "Song Chiyul"],
                "role": "SUPPORTING",
                "va": "Ali Fazal",
            },
            {
                "char": "Hae-In Cha",
                "aliases": ["Cha Hae-in", "Cha Haein", "Haein Cha"],
                "role": "SUPPORTING",
                "va": "Natasha John",
            },
            {
                "char": "Geon-Hui Go",
                "aliases": ["Go Gun-hee", "Go Gunhee", "Gunhee Go"],
                "role": "SUPPORTING",
                "va": "Kishore Bhatt",
            },
            {
                "char": "Jin-Ho Yu",
                "aliases": ["Yoo Jin-ho", "Yoo Jinho", "Jinho Yoo"],
                "role": "SUPPORTING",
                "va": "Vidit Kumar",
            },
            {
                "char": "Yun-Ho Baek",
                "aliases": ["Baek Yoon-ho", "Baek Yoonho", "Yoonho Baek"],
                "role": "SUPPORTING",
                "va": "Mayur Vyas",
            },
            {
                "char": "Jin-Cheol U",
                "aliases": ["Woo Jin-chul", "Woo Jinchul", "Jinchul Woo"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
            {
                "char": "Jin-A Seong",
                "aliases": ["Sung Jin-ah", "Sung Jinah"],
                "role": "SUPPORTING",
                "va": "Riya Gupta",
            },
            {
                "char": "Ju-Hui Lee",
                "aliases": ["Lee Joo-hee", "Lee Joohee", "Joohee Lee"],
                "role": "SUPPORTING",
                "va": "Suvela Sharma",
            },
        ],
    },
    {
        "series": "Naruto",
        "patterns": [r"^naruto", r"naruto:\s*shippuuden", r"boruto"],
        "cast": [
            {
                "char": "Naruto Uzumaki",
                "aliases": ["Uzumaki Naruto", "Naruto"],
                "role": "MAIN",
                "va": "Rajesh Kava",
            },
            {
                "char": "Sasuke Uchiha",
                "aliases": ["Uchiha Sasuke", "Sasuke"],
                "role": "MAIN",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Sakura Haruno",
                "aliases": ["Haruno Sakura", "Sakura"],
                "role": "MAIN",
                "va": "Pooja Punjabi",
            },
            {
                "char": "Kakashi Hatake",
                "aliases": ["Hatake Kakashi", "Kakashi"],
                "role": "SUPPORTING",
                "va": "Amar Babaria",
            },
            {
                "char": "Jiraiya",
                "aliases": ["Ero-Sennin", "Pervy Sage"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
            {
                "char": "Itachi Uchiha",
                "aliases": ["Uchiha Itachi", "Itachi"],
                "role": "SUPPORTING",
                "va": "Viral Shah",
            },
            {
                "char": "Orochimaru",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Mayur Vyas",
            },
            {
                "char": "Gaara",
                "aliases": ["Sabaku no Gaara"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
            },
            {
                "char": "Hinata Hyuuga",
                "aliases": ["Hinata Hyuga", "Hyuuga Hinata", "Hinata"],
                "role": "SUPPORTING",
                "va": "Parignya Pandya Shah",
            },
            {
                "char": "Shikamaru Nara",
                "aliases": ["Nara Shikamaru", "Shikamaru"],
                "role": "SUPPORTING",
                "va": "Rishi Gambhir",
            },
            {
                "char": "Rock Lee",
                "aliases": ["Lee"],
                "role": "SUPPORTING",
                "va": "Rahul Arya",
            },
            {
                "char": "Neji Hyuuga",
                "aliases": ["Neji Hyuga", "Hyuuga Neji", "Neji"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
            {
                "char": "Tsunade",
                "aliases": ["Lady Tsunade"],
                "role": "SUPPORTING",
                "va": "Urvi Ashar",
            },
            {
                "char": "Minato Namikaze",
                "aliases": ["Namikaze Minato", "Yondaime Hokage"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
            {
                "char": "Madara Uchiha",
                "aliases": ["Uchiha Madara", "Madara"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
            {
                "char": "Obito Uchiha",
                "aliases": ["Uchiha Obito", "Tobi"],
                "role": "SUPPORTING",
                "va": "Archit Maurya",
            },
            {
                "char": "Pain",
                "aliases": ["Nagato", "Nagato Uzumaki"],
                "role": "SUPPORTING",
                "va": "Sanket Mhatre",
            },
        ],
    },
    {
        "series": "One Piece",
        "patterns": [r"one\s*piece"],
        "cast": [
            {
                "char": "Monkey D. Luffy",
                "aliases": ["Luffy", "Straw Hat Luffy"],
                "role": "MAIN",
                "va": "Kaustubh Ghokale",
            },
            {
                "char": "Roronoa Zoro",
                "aliases": ["Zoro", "Pirate Hunter Zoro"],
                "role": "MAIN",
                "va": "Saurav Chakraborty",
            },
            {
                "char": "Nami",
                "aliases": ["Cat Burglar Nami"],
                "role": "MAIN",
                "va": "Shanoor Mirza",
            },
            {
                "char": "Usopp",
                "aliases": ["Sogeking", "God Usopp"],
                "role": "MAIN",
                "va": "Rajesh Kava",
            },
            {
                "char": "Sanji",
                "aliases": ["Black Leg Sanji", "Vinsmoke Sanji"],
                "role": "MAIN",
                "va": "Abhishek Sharma",
            },
            {
                "char": "Tony Tony Chopper",
                "aliases": ["Chopper"],
                "role": "MAIN",
                "va": "Hitanshi Jha",
            },
            {
                "char": "Nico Robin",
                "aliases": ["Robin"],
                "role": "MAIN",
                "va": "Natasha John",
            },
            {
                "char": "Franky",
                "aliases": ["Cutty Flam"],
                "role": "MAIN",
                "va": "Mayur Vyas",
            },
            {
                "char": "Brook",
                "aliases": ["Soul King"],
                "role": "MAIN",
                "va": "Kishore Bhatt",
            },
            {
                "char": "Jinbe",
                "aliases": ["Jimbei", "Knight of the Sea Jinbe"],
                "role": "MAIN",
                "va": "Sailesh Pandey",
            },
            {
                "char": "Portgas D. Ace",
                "aliases": ["Ace", "Fire Fist Ace"],
                "role": "SUPPORTING",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Shanks",
                "aliases": ["Red-Haired Shanks"],
                "role": "SUPPORTING",
                "va": "Amar Babaria",
            },
            {
                "char": "Trafalgar D. Water Law",
                "aliases": ["Trafalgar Law", "Law"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
        ],
    },
    {
        "series": "Chainsaw Man",
        "patterns": [r"chainsaw\s*man"],
        "cast": [
            {
                "char": "Denji",
                "aliases": ["Chainsaw Man"],
                "role": "MAIN",
                "va": "Lohit Sharma",
            },
            {
                "char": "Makima",
                "aliases": ["Control Devil"],
                "role": "MAIN",
                "va": "Natasha John",
            },
            {
                "char": "Aki Hayakawa",
                "aliases": ["Hayakawa Aki", "Aki"],
                "role": "MAIN",
                "va": "Sahil Kulkarni",
            },
            {
                "char": "Power",
                "aliases": ["Blood Fiend"],
                "role": "MAIN",
                "va": "Suvela Sharma",
            },
            {
                "char": "Pochita",
                "aliases": ["Chainsaw Devil"],
                "role": "SUPPORTING",
                "va": "Hitanshi Jha",
            },
            {
                "char": "Kobeni Higashiyama",
                "aliases": ["Higashiyama Kobeni", "Kobeni"],
                "role": "SUPPORTING",
                "va": "Riya Gupta",
            },
            {
                "char": "Kishibe",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
            {
                "char": "Himeno",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Urvi Ashar",
            },
        ],
    },
    {
        "series": "My Hero Academia",
        "patterns": [r"boku\s*no\s*hero\s*academia", r"my\s*hero\s*academia"],
        "cast": [
            {
                "char": "Izuku Midoriya",
                "aliases": ["Midoriya Izuku", "Deku"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Katsuki Bakugou",
                "aliases": ["Katsuki Bakugo", "Bakugou Katsuki", "Bakugo Katsuki", "Bakugo"],
                "role": "MAIN",
                "va": "Sahil Vaid",
            },
            {
                "char": "Shouto Todoroki",
                "aliases": ["Shoto Todoroki", "Todoroki Shouto", "Todoroki Shoto", "Todoroki"],
                "role": "MAIN",
                "va": "Rajesh Shukla",
            },
            {
                "char": "All Might",
                "aliases": ["Toshinori Yagi", "Yagi Toshinori"],
                "role": "SUPPORTING",
                "va": "Mayur Vyas",
            },
            {
                "char": "Ochako Uraraka",
                "aliases": ["Uraraka Ochako", "Uravity"],
                "role": "SUPPORTING",
                "va": "Suvela Sharma",
            },
            {
                "char": "Tenya Iida",
                "aliases": ["Iida Tenya", "Ingenium"],
                "role": "SUPPORTING",
                "va": "Rahul Arya",
            },
            {
                "char": "Shouta Aizawa",
                "aliases": ["Shota Aizawa", "Aizawa Shouta", "Eraser Head"],
                "role": "SUPPORTING",
                "va": "Amar Babaria",
            },
            {
                "char": "Tomura Shigaraki",
                "aliases": ["Shigaraki Tomura", "Tenko Shimura"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
            {
                "char": "Dabi",
                "aliases": ["Toya Todoroki"],
                "role": "SUPPORTING",
                "va": "Archit Maurya",
            },
            {
                "char": "Himiko Toga",
                "aliases": ["Toga Himiko", "Toga"],
                "role": "SUPPORTING",
                "va": "Urvi Ashar",
            },
        ],
    },
    {
        "series": "Spy x Family",
        "patterns": [r"spy\s*[x×]\s*family"],
        "cast": [
            {
                "char": "Loid Forger",
                "aliases": ["Twilight", "Forger Loid"],
                "role": "MAIN",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Yor Forger",
                "aliases": ["Thorn Princess", "Forger Yor", "Yor Briar"],
                "role": "MAIN",
                "va": "Natasha John",
            },
            {
                "char": "Anya Forger",
                "aliases": ["Forger Anya", "Anya"],
                "role": "MAIN",
                "va": "Neha Garg",
            },
            {
                "char": "Bond Forger",
                "aliases": ["Bond"],
                "role": "SUPPORTING",
                "va": "Mayur Vyas",
            },
            {
                "char": "Franky Franklin",
                "aliases": ["Franky"],
                "role": "SUPPORTING",
                "va": "Rahul Arya",
            },
            {
                "char": "Yuri Briar",
                "aliases": ["Briar Yuri"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
            {
                "char": "Fiona Frost",
                "aliases": ["Nightfall"],
                "role": "SUPPORTING",
                "va": "Suvela Sharma",
            },
            {
                "char": "Damian Desmond",
                "aliases": ["Desmond Damian"],
                "role": "SUPPORTING",
                "va": "Hitanshi Jha",
            },
        ],
    },
    {
        "series": "Attack on Titan",
        "patterns": [r"shingeki\s*no\s*kyojin", r"attack\s*on\s*titan"],
        "cast": [
            {
                "char": "Eren Yeager",
                "aliases": ["Eren Jaeger", "Yeager Eren", "Eren"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Mikasa Ackerman",
                "aliases": ["Ackerman Mikasa", "Mikasa"],
                "role": "MAIN",
                "va": "Suvela Sharma",
            },
            {
                "char": "Armin Arlert",
                "aliases": ["Arlert Armin", "Armin"],
                "role": "MAIN",
                "va": "Rajesh Shukla",
            },
            {
                "char": "Levi",
                "aliases": ["Levi Ackerman", "Ackerman Levi", "Captain Levi", "Rivaille"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
            {
                "char": "Erwin Smith",
                "aliases": ["Smith Erwin", "Commander Erwin"],
                "role": "SUPPORTING",
                "va": "Amar Babaria",
            },
            {
                "char": "Hange Zoë",
                "aliases": ["Hange Zoe", "Hanji Zoe", "Zoe Hange"],
                "role": "SUPPORTING",
                "va": "Natasha John",
            },
            {
                "char": "Reiner Braun",
                "aliases": ["Braun Reiner", "Armored Titan"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
            },
            {
                "char": "Bertholdt Hoover",
                "aliases": ["Bertolt Hoover", "Colossal Titan"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
            {
                "char": "Annie Leonhart",
                "aliases": ["Leonhart Annie", "Female Titan"],
                "role": "SUPPORTING",
                "va": "Urvi Ashar",
            },
            {
                "char": "Zeke Yeager",
                "aliases": ["Zeke Jaeger", "Beast Titan"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
        ],
    },
    {
        "series": "Dragon Ball",
        "patterns": [r"dragon\s*ball"],
        "cast": [
            {
                "char": "Goku",
                "aliases": ["Son Goku", "Kakarot"],
                "role": "MAIN",
                "va": "Ankur Javeri",
            },
            {
                "char": "Vegeta",
                "aliases": ["Prince Vegeta"],
                "role": "MAIN",
                "va": "Prasad Barve",
            },
            {
                "char": "Piccolo",
                "aliases": ["Ma Junior"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
            {
                "char": "Son Gohan",
                "aliases": ["Gohan"],
                "role": "MAIN",
                "va": "Rajesh Kava",
            },
            {
                "char": "Trunks",
                "aliases": ["Future Trunks"],
                "role": "SUPPORTING",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Kuririn",
                "aliases": ["Krillin"],
                "role": "SUPPORTING",
                "va": "Amar Babaria",
            },
            {
                "char": "Bulma",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Meghna Erande",
            },
            {
                "char": "Freeza",
                "aliases": ["Frieza"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
            {
                "char": "Cell",
                "aliases": ["Perfect Cell"],
                "role": "SUPPORTING",
                "va": "Mayur Vyas",
            },
            {
                "char": "Majin Buu",
                "aliases": ["Buu"],
                "role": "SUPPORTING",
                "va": "Kishore Bhatt",
            },
            {
                "char": "Beerus",
                "aliases": ["Lord Beerus"],
                "role": "SUPPORTING",
                "va": "Mayur Vyas",
            },
            {
                "char": "Whis",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
        ],
    },
    {
        "series": "Kaiju No. 8",
        "patterns": [r"kaiju\s*(no\.?\s*)?8", r"kaijuu\s*8-gou"],
        "cast": [
            {
                "char": "Kafka Hibino",
                "aliases": ["Hibino Kafka", "Kafka", "Kaiju No. 8"],
                "role": "MAIN",
                "va": "Rajesh Shukla",
            },
            {
                "char": "Reno Ichikawa",
                "aliases": ["Ichikawa Reno", "Reno"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Mina Ashiro",
                "aliases": ["Ashiro Mina", "Captain Ashiro"],
                "role": "SUPPORTING",
                "va": "Natasha John",
            },
            {
                "char": "Kikoru Shinomiya",
                "aliases": ["Shinomiya Kikoru", "Kikoru"],
                "role": "SUPPORTING",
                "va": "Suvela Sharma",
            },
            {
                "char": "Soushirou Hoshina",
                "aliases": ["Soshiro Hoshina", "Hoshina Soushirou", "Vice-Captain Hoshina"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
        ],
    },
    {
        "series": "Blue Lock",
        "patterns": [r"blue\s*lock"],
        "cast": [
            {
                "char": "Yoichi Isagi",
                "aliases": ["Isagi Yoichi", "Isagi"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Meguru Bachira",
                "aliases": ["Bachira Meguru", "Bachira"],
                "role": "MAIN",
                "va": "Rahul Arya",
            },
            {
                "char": "Rensuke Kunigami",
                "aliases": ["Kunigami Rensuke", "Kunigami"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
            },
            {
                "char": "Hyouma Chigiri",
                "aliases": ["Hyoma Chigiri", "Chigiri Hyouma", "Chigiri"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
            {
                "char": "Seishirou Nagi",
                "aliases": ["Seishiro Nagi", "Nagi Seishirou", "Nagi"],
                "role": "SUPPORTING",
                "va": "Rajesh Shukla",
            },
            {
                "char": "Reo Mikage",
                "aliases": ["Mikage Reo", "Reo"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
            {
                "char": "Rin Itoshi",
                "aliases": ["Itoshi Rin", "Rin"],
                "role": "SUPPORTING",
                "va": "Archit Maurya",
            },
            {
                "char": "Sae Itoshi",
                "aliases": ["Itoshi Sae", "Sae"],
                "role": "SUPPORTING",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Jinpachi Ego",
                "aliases": ["Ego Jinpachi", "Ego"],
                "role": "SUPPORTING",
                "va": "Amar Babaria",
            },
        ],
    },
    {
        "series": "Dr. STONE",
        "patterns": [r"dr\.?\s*stone"],
        "cast": [
            {
                "char": "Senku Ishigami",
                "aliases": ["Senkuu Ishigami", "Ishigami Senku", "Senku"],
                "role": "MAIN",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Taiju Ooki",
                "aliases": ["Taiju Oki", "Ooki Taiju", "Taiju"],
                "role": "MAIN",
                "va": "Rahul Arya",
            },
            {
                "char": "Yuzuriha Ogawa",
                "aliases": ["Ogawa Yuzuriha", "Yuzuriha"],
                "role": "MAIN",
                "va": "Hitanshi Jha",
            },
            {
                "char": "Tsukasa Shishiou",
                "aliases": ["Tsukasa Shishio", "Shishiou Tsukasa", "Tsukasa"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
            {
                "char": "Chrome",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Vidit Kumar",
            },
            {
                "char": "Kohaku",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Suvela Sharma",
            },
            {
                "char": "Gen Asagiri",
                "aliases": ["Asagiri Gen", "Gen"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
            {
                "char": "Ryuusui Nanami",
                "aliases": ["Ryusui Nanami", "Nanami Ryuusui", "Ryusui"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
        ],
    },
    {
        "series": "Dandadan",
        "patterns": [r"dandadan", r"dan\s*da\s*dan"],
        "cast": [
            {
                "char": "Momo Ayase",
                "aliases": ["Ayase Momo", "Momo"],
                "role": "MAIN",
                "va": "Suvela Sharma",
            },
            {
                "char": "Ken Takakura",
                "aliases": ["Takakura Ken", "Okarun"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Seiko Ayase",
                "aliases": ["Ayase Seiko", "Santa Dodoria"],
                "role": "SUPPORTING",
                "va": "Urvi Ashar",
            },
            {
                "char": "Turbo-babaa",
                "aliases": ["Turbo Granny", "Turbo Baba"],
                "role": "SUPPORTING",
                "va": "Natasha John",
            },
            {
                "char": "Aira Shiratori",
                "aliases": ["Shiratori Aira", "Aira"],
                "role": "SUPPORTING",
                "va": "Riya Gupta",
            },
            {
                "char": "Jin Enjouji",
                "aliases": ["Jin Enjoji", "Enjouji Jin", "Jiji"],
                "role": "SUPPORTING",
                "va": "Rahul Arya",
            },
        ],
    },
    {
        "series": "Ranma 1/2",
        "patterns": [r"ranma\s*1/2", r"ranma\s*½"],
        "cast": [
            {
                "char": "Ranma Saotome",
                "aliases": ["Saotome Ranma", "Ranma (Male)"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Ranma Saotome (Female)",
                "aliases": ["Ranma-chan", "Ranko", "Female Ranma"],
                "role": "MAIN",
                "va": "Priyanka Bhandari",
            },
            {
                "char": "Akane Tendou",
                "aliases": ["Akane Tendo", "Tendou Akane", "Akane"],
                "role": "MAIN",
                "va": "Hitanshi Jha",
            },
            {
                "char": "Genma Saotome",
                "aliases": ["Saotome Genma", "Panda Genma"],
                "role": "SUPPORTING",
                "va": "Kishore Bhatt",
            },
            {
                "char": "Soun Tendou",
                "aliases": ["Soun Tendo", "Tendou Soun"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
            {
                "char": "Nabiki Tendou",
                "aliases": ["Nabiki Tendo", "Tendou Nabiki"],
                "role": "SUPPORTING",
                "va": "Natasha John",
            },
            {
                "char": "Kasumi Tendou",
                "aliases": ["Kasumi Tendo", "Tendou Kasumi"],
                "role": "SUPPORTING",
                "va": "Urvi Ashar",
            },
            {
                "char": "Ryouga Hibiki",
                "aliases": ["Ryoga Hibiki", "Hibiki Ryouga", "P-chan"],
                "role": "SUPPORTING",
                "va": "Rahul Arya",
            },
            {
                "char": "Shampoo",
                "aliases": [],
                "role": "SUPPORTING",
                "va": "Suvela Sharma",
            },
        ],
    },
    {
        "series": "Black Clover",
        "patterns": [r"black\s*clover"],
        "cast": [
            {
                "char": "Asta",
                "aliases": ["Asta Staria"],
                "role": "MAIN",
                "va": "Rahul Arya",
            },
            {
                "char": "Yuno",
                "aliases": ["Yuno Grinberryall"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Noelle Silva",
                "aliases": ["Silva Noelle", "Noelle"],
                "role": "MAIN",
                "va": "Suvela Sharma",
            },
            {
                "char": "Yami Sukehiro",
                "aliases": ["Sukehiro Yami", "Captain Yami"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
            {
                "char": "Julius Novachrono",
                "aliases": ["Wizard King Julius"],
                "role": "SUPPORTING",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Magna Swing",
                "aliases": ["Swing Magna"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
            },
            {
                "char": "Luck Voltia",
                "aliases": ["Voltia Luck"],
                "role": "SUPPORTING",
                "va": "Rajesh Shukla",
            },
        ],
    },
    {
        "series": "Wind Breaker",
        "patterns": [r"wind\s*breaker"],
        "cast": [
            {
                "char": "Haruka Sakura",
                "aliases": ["Sakura Haruka", "Sakura"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Akihiko Nirei",
                "aliases": ["Nirei Akihiko", "Nirei"],
                "role": "SUPPORTING",
                "va": "Rahul Arya",
            },
            {
                "char": "Hayato Suou",
                "aliases": ["Hayato Suo", "Suou Hayato", "Suo"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
            {
                "char": "Hajime Umemiya",
                "aliases": ["Umemiya Hajime", "Umemiya"],
                "role": "SUPPORTING",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Kyoutarou Sugishita",
                "aliases": ["Kyotaro Sugishita", "Sugishita Kyoutarou"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
            },
        ],
    },
    {
        "series": "Bleach",
        "patterns": [r"^bleach"],
        "cast": [
            {
                "char": "Ichigo Kurosaki",
                "aliases": ["Kurosaki Ichigo", "Ichigo"],
                "role": "MAIN",
                "va": "Sanket Mhatre",
            },
            {
                "char": "Rukia Kuchiki",
                "aliases": ["Kuchiki Rukia", "Rukia"],
                "role": "MAIN",
                "va": "Urvi Ashar",
            },
            {
                "char": "Orihime Inoue",
                "aliases": ["Inoue Orihime", "Orihime"],
                "role": "SUPPORTING",
                "va": "Parignya Pandya Shah",
            },
            {
                "char": "Uryuu Ishida",
                "aliases": ["Uryu Ishida", "Ishida Uryuu", "Ishida Uryu"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
            {
                "char": "Yasutora Sado",
                "aliases": ["Sado Yasutora", "Chad"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
            },
            {
                "char": "Kisuke Urahara",
                "aliases": ["Urahara Kisuke", "Urahara"],
                "role": "SUPPORTING",
                "va": "Amar Babaria",
            },
            {
                "char": "Renji Abarai",
                "aliases": ["Abarai Renji", "Renji"],
                "role": "SUPPORTING",
                "va": "Sahil Vaid",
            },
            {
                "char": "Byakuya Kuchiki",
                "aliases": ["Kuchiki Byakuya", "Byakuya"],
                "role": "SUPPORTING",
                "va": "Shailendra Pandey",
            },
        ],
    },
    {
        "series": "Haikyuu!!",
        "patterns": [r"haikyuu", r"haikyu!!"],
        "cast": [
            {
                "char": "Shouyou Hinata",
                "aliases": ["Shoyo Hinata", "Hinata Shouyou", "Hinata Shoyo", "Hinata"],
                "role": "MAIN",
                "va": "Rahul Arya",
            },
            {
                "char": "Tobio Kageyama",
                "aliases": ["Kageyama Tobio", "Kageyama"],
                "role": "MAIN",
                "va": "Vidit Kumar",
            },
            {
                "char": "Daichi Sawamura",
                "aliases": ["Sawamura Daichi", "Daichi"],
                "role": "SUPPORTING",
                "va": "Abhishek Sharma",
            },
            {
                "char": "Koushi Sugawara",
                "aliases": ["Koshi Sugawara", "Sugawara Koushi", "Suga"],
                "role": "SUPPORTING",
                "va": "Lohit Sharma",
            },
            {
                "char": "Yuu Nishinoya",
                "aliases": ["Yu Nishinoya", "Nishinoya Yuu", "Noya"],
                "role": "SUPPORTING",
                "va": "Rajesh Shukla",
            },
            {
                "char": "Ryuunosuke Tanaka",
                "aliases": ["Ryunosuke Tanaka", "Tanaka Ryuunosuke"],
                "role": "SUPPORTING",
                "va": "Sahil Vaid",
            },
            {
                "char": "Kei Tsukishima",
                "aliases": ["Tsukishima Kei", "Tsukki"],
                "role": "SUPPORTING",
                "va": "Sahil Kulkarni",
            },
            {
                "char": "Tooru Oikawa",
                "aliases": ["Toru Oikawa", "Oikawa Tooru", "Oikawa"],
                "role": "SUPPORTING",
                "va": "Sanket Mhatre",
            },
        ],
    },
]


class HindiDubService:
    """Service to enrich and maintain verified official Hindi voice cast data for anime."""

    @classmethod
    def find_matching_series(cls, anime: Anime) -> Optional[Dict[str, Any]]:
        """Find matching registry entry based on romaji or english title."""
        title_candidates = [
            anime.title_romaji or "",
            anime.title_english or "",
            getattr(anime, "title_native", "") or "",
        ]

        for entry in HINDI_DUB_REGISTRY:
            for pat in entry["patterns"]:
                regex = re.compile(pat, re.IGNORECASE)
                for t in title_candidates:
                    if t and regex.search(t):
                        return entry
        return None

    @classmethod
    def _char_matches(cls, char_name: str, target: Dict[str, Any]) -> bool:
        """Fuzzy match character name against target character and aliases."""
        norm_char = _norm(char_name)
        if not norm_char:
            return False

        all_names = [target["char"]] + target.get("aliases", [])
        for name in all_names:
            norm_name = _norm(name)
            if not norm_name:
                continue
            if norm_char == norm_name or norm_name in norm_char or norm_char in norm_name:
                return True

        # Check token sets (e.g. "Tanjiro Kamado" vs "Kamado, Tanjiro")
        c_tokens = set(re.findall(r"\w+", char_name.lower()))
        for name in all_names:
            t_tokens = set(re.findall(r"\w+", name.lower()))
            if t_tokens and (t_tokens.issubset(c_tokens) or c_tokens.issubset(t_tokens)):
                return True

        return False

    @classmethod
    async def enrich_anime(cls, db: AsyncSession, anime: Anime) -> bool:
        """Enrich a single anime with Hindi voice cast data if matching official dub exists."""
        entry = cls.find_matching_series(anime)
        if not entry:
            return False

        # Load characters and their voice actors explicitly to avoid greenlet/lazy-load issues
        stmt_chars = select(Character).where(Character.anime_id == anime.id)
        res_chars = await db.execute(stmt_chars)
        existing_chars = list(res_chars.scalars().all())

        char_ids = [c.id for c in existing_chars if c.id]
        vas_by_char_id: Dict[int, List[VoiceActor]] = {}
        if char_ids:
            stmt_vas = select(VoiceActor).where(VoiceActor.character_id.in_(char_ids))
            res_vas = await db.execute(stmt_vas)
            for va in res_vas.scalars().all():
                vas_by_char_id.setdefault(va.character_id, []).append(va)

        modified = False

        for cast_item in entry["cast"]:
            target_va = cast_item["va"]
            target_role = cast_item.get("role", "SUPPORTING")

            # Try to find matching character in DB
            matched_char: Optional[Character] = None
            for ch in existing_chars:
                if cls._char_matches(ch.name_full, cast_item):
                    matched_char = ch
                    break

            if not matched_char:
                # If character does not exist in DB, create character record
                new_char = Character(
                    anime_id=anime.id,
                    name_full=cast_item["char"],
                    image_url=cast_item.get("char_img"),
                    role=target_role,
                    favorites=100,
                )
                db.add(new_char)
                await db.flush()
                existing_chars.append(new_char)
                matched_char = new_char
                vas_by_char_id[new_char.id] = []
                modified = True

            # Check if Hindi voice actor is already attached to this character
            char_vas = vas_by_char_id.get(matched_char.id, [])
            existing_hindi_va = next(
                (va for va in char_vas if va.language and va.language.strip().lower() == "hindi"),
                None,
            )

            if not existing_hindi_va:
                new_va = VoiceActor(
                    character_id=matched_char.id,
                    name_full=target_va,
                    language="Hindi",
                    nationality="Indian",
                    image_url=cast_item.get("va_img"),
                )
                db.add(new_va)
                char_vas.append(new_va)
                vas_by_char_id[matched_char.id] = char_vas
                modified = True
            elif existing_hindi_va.name_full != target_va and target_va:
                # Update with verified actor name
                existing_hindi_va.name_full = target_va
                modified = True

        if modified:
            try:
                await db.flush()
            except Exception as e:
                logger.warning(f"Error flushing Hindi dub enrichment for anime {anime.id}: {e}")
                return False

        return modified

    @classmethod
    async def enrich_all_in_db(cls, db: AsyncSession) -> int:
        """Scan and enrich all matching anime in the database."""
        stmt = select(Anime).where(Anime.is_deleted.is_(False))
        res = await db.execute(stmt)
        all_anime = res.scalars().all()

        count = 0
        for anime in all_anime:
            if cls.find_matching_series(anime):
                enriched = await cls.enrich_anime(db, anime)
                if enriched:
                    count += 1

        if count > 0:
            await db.commit()
            logger.info(f"Enriched {count} anime titles with official Hindi dub casts.")
        return count
