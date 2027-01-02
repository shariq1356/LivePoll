import React from 'react';
import CreatePoll from '../components/CreatePoll';
import './HomePage.css';

const HomePage = () => {
  return (
    <div className="home-page">
      <div className="header">
        <h1>LivePoll</h1>
        <p>Create a poll, share it, and watch votes come in live.</p>
      </div>
      <CreatePoll />
    </div>
  );
};

export default HomePage;
