-- 007_question_topic.sql
ALTER TABLE questions ADD COLUMN topic VARCHAR(100);
CREATE INDEX idx_questions_topic ON questions(topic);
